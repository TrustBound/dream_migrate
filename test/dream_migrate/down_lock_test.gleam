//// Tests for the down lock of a PostgreSQL database: locking it, the
//// refusal of down while it is locked, and unlocking it.

import dream_migrate/migration.{apply_migrations, revert_migration, unlock_down}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{Applied, Down, LockDown, Ran, Report, UnlockDown}
import dream_migrate/settings.{allow_locked_down, folder, lock_down, settings}
import dream_test/matchers.{
  be_equal, be_error, be_ok, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{read_texts}
import fixtures/test_database.{with_test_database}
import gleam/option.{None, Some}
import matchers/extract_kind_name.{extract_kind_name}
import matchers/extract_lock_change_without_time.{
  extract_lock_change_without_time,
}
import matchers/extract_message.{extract_message}
import snippets/revert_app.{revert}
import snippets/unlock_app.{unlock_staging_copy}

const actions_sql = "SELECT action FROM _migration_history ORDER BY id"

const lock_rows_sql =
  "SELECT action || ' ' || outcome || ' ' || done_by FROM _migration_history WHERE action IN ('lock_down', 'unlock_down') ORDER BY id"

const unlock_reason_sql =
  "SELECT coalesce(reason, 'no reason') FROM _migration_history WHERE action = 'unlock_down'"

pub fn tests() -> TestSuite {
  describe("the down lock", [
    group("locking down", [
      it("writes a lock row before the migrations", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)

        // Act
        let actions = read_texts(config, actions_sql)

        // Assert
        actions
        |> should
        |> be_equal(["lock_down", "up", "up"])
        |> or_fail_with("Expected the lock row before both migrations")
      }),
      it("locks down even when a migration fails", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/failing")
          |> lock_down
        let _failed = apply_migrations(postgres(config), locking_settings)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal(["lock_down applied dream"])
        |> or_fail_with("Expected the lock row of the failed run")
      }),
      it("records who locked down", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal(["lock_down applied dream"])
        |> or_fail_with("Expected one applied lock row by the role dream")
      }),
      it("says that the run locked down, and who locked it", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down

        // Act
        let report = apply_migrations(postgres(config), locking_settings)

        // Assert
        report
        |> should
        |> be_ok()
        |> extract_lock_change_without_time()
        |> be_equal(Some(#(LockDown, "dream", None)))
        |> or_fail_with("Expected the run to say that dream locked down")
      }),
      it("says nothing about the lock on a run while down is locked", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _first = apply_migrations(postgres(config), locking_settings)

        // Act
        let report = apply_migrations(postgres(config), locking_settings)

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(ran: [], down_lock: None))
        |> or_fail_with("Expected no lock change and nothing applied")
      }),
      it("writes no second lock row while down is locked", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _first = apply_migrations(postgres(config), locking_settings)
        let _second = apply_migrations(postgres(config), locking_settings)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal(["lock_down applied dream"])
        |> or_fail_with("Expected only the first lock row")
      }),
      it("locks down only the database that it ran on", fn() {
        use locked_config <- with_test_database()
        use other_config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _locked =
          apply_migrations(postgres(locked_config), locking_settings)
        let _applied_other =
          apply_migrations(
            postgres(other_config),
            settings() |> folder("test/fixtures/runs/order_both"),
          )

        // Act
        let report = revert(other_config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "20260102090000-add_widget_colors",
              action: Down,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected down to run on the other database")
      }),
    ]),
    group("down while it is locked", [
      it("refuses down, and says who locked it", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("down is locked on this database (by dream at ")
        |> or_fail_with("Expected down to be refused as locked by dream")
      }),
      it("says that down was refused as a conflict", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("conflict")
        |> or_fail_with("Expected a conflict")
      }),
      it("runs down when locked down is allowed", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let allowing_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> allow_locked_down
        let _applied = apply_migrations(postgres(config), locking_settings)

        // Act
        let report = revert_migration(postgres(config), allowing_settings)

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "20260102090000-add_widget_colors",
              action: Down,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected add_widget_colors to be reverted")
      }),
      it("stays locked after a down that was allowed", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let allowing_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> allow_locked_down
        let _applied = apply_migrations(postgres(config), locking_settings)
        let _allowed = revert_migration(postgres(config), allowing_settings)

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("down is locked on this database")
        |> or_fail_with("Expected down to stay locked")
      }),
    ]),
    group("unlocking down", [
      it("writes an unlock row with who unlocked it", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)
        let _unlocked = unlock_staging_copy(config)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal(["lock_down applied dream", "unlock_down applied dream"])
        |> or_fail_with("Expected a lock row and an unlock row by dream")
      }),
      it("says who unlocked down and why", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)

        // Act
        let report = unlock_staging_copy(config)

        // Assert
        report
        |> should
        |> be_ok()
        |> extract_lock_change_without_time()
        |> be_equal(
          Some(#(UnlockDown, "dream", Some("staging copy of production"))),
        )
        |> or_fail_with("Expected the unlock by dream with its reason")
      }),
      it("says nothing changed when down was not locked", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let report = unlock_staging_copy(config)

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(ran: [], down_lock: None))
        |> or_fail_with("Expected no lock change")
      }),
      it("records why down was unlocked", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)
        let _unlocked = unlock_staging_copy(config)

        // Act
        let reasons = read_texts(config, unlock_reason_sql)

        // Assert
        reasons
        |> should
        |> be_equal(["staging copy of production"])
        |> or_fail_with("Expected the reason of the unlock")
      }),
      it("unlocks down without a reason", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)
        let _unlocked = unlock_down(postgres(config), settings(), reason: None)

        // Act
        let reasons = read_texts(config, unlock_reason_sql)

        // Assert
        reasons
        |> should
        |> be_equal(["no reason"])
        |> or_fail_with("Expected an unlock row with no reason")
      }),
      it("lets down run after an unlock", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)
        let _unlocked = unlock_staging_copy(config)

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "20260102090000-add_widget_colors",
              action: Down,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected add_widget_colors to be reverted")
      }),
      it("writes nothing when down is not locked", fn() {
        use config <- with_test_database()
        // Arrange
        let _unlocked = unlock_staging_copy(config)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal([])
        |> or_fail_with("Expected no lock or unlock row")
      }),
      it("locks down again on the next locking run", fn() {
        use config <- with_test_database()
        // Arrange
        let locking_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> lock_down
        let _applied = apply_migrations(postgres(config), locking_settings)
        let _unlocked = unlock_staging_copy(config)
        let _locked_again = apply_migrations(postgres(config), locking_settings)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal([
          "lock_down applied dream", "unlock_down applied dream",
          "lock_down applied dream",
        ])
        |> or_fail_with("Expected the lock, the unlock and a new lock")
      }),
    ]),
  ])
}
