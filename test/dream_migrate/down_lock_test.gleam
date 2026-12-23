//// Tests for the down lock of a PostgreSQL database: locking it, the
//// refusal of down while it is locked, and unlocking it.

import dream_migrate/migration.{remove_down_lock, run_revert, set_down_lock}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{
  Applied, Down, LockDown, Ran, Report, UnlockDown, Up,
}
import dream_migrate/settings.{folder, set_locked_down_allowed, settings}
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
import snippets/lock_app.{lock_production}
import snippets/migrate_app.{migrate}
import snippets/revert_app.{revert}
import snippets/unlock_app.{unlock_staging_copy}

const lock_rows_sql =
  "SELECT action || ' ' || outcome || ' ' || done_by FROM _migration_history WHERE action IN ('lock_down', 'unlock_down') ORDER BY id"

const lock_reason_sql =
  "SELECT coalesce(reason, 'no reason') FROM _migration_history WHERE action = 'lock_down'"

const unlock_reason_sql =
  "SELECT coalesce(reason, 'no reason') FROM _migration_history WHERE action = 'unlock_down'"

pub fn tests() -> TestSuite {
  describe("the down lock", [
    group("locking down", [
      it("writes a lock row with who locked it", fn() {
        use config <- with_test_database()
        // Arrange
        let _locked = lock_production(config)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal(["lock_down applied dream"])
        |> or_fail_with("Expected one applied lock row by the role dream")
      }),
      it("records why down was locked", fn() {
        use config <- with_test_database()
        // Arrange
        let _locked = lock_production(config)

        // Act
        let reasons = read_texts(config, lock_reason_sql)

        // Assert
        reasons
        |> should
        |> be_equal(["production"])
        |> or_fail_with("Expected the reason of the lock")
      }),
      it("locks down without a reason", fn() {
        use config <- with_test_database()
        // Arrange
        let _locked = set_down_lock(postgres(config), settings(), reason: None)

        // Act
        let reasons = read_texts(config, lock_reason_sql)

        // Assert
        reasons
        |> should
        |> be_equal(["no reason"])
        |> or_fail_with("Expected a lock row with no reason")
      }),
      it("says who locked down and why", fn() {
        use config <- with_test_database()
        // Act
        let report = lock_production(config)

        // Assert
        report
        |> should
        |> be_ok()
        |> extract_lock_change_without_time()
        |> be_equal(Some(#(LockDown, "dream", Some("production"))))
        |> or_fail_with("Expected the lock by dream with its reason")
      }),
      it("says nothing changed when down is already locked", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = lock_production(config)

        // Act
        let report = lock_production(config)

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(ran: [], down_lock: None))
        |> or_fail_with("Expected no lock change")
      }),
      it("writes no second lock row while down is locked", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = lock_production(config)
        let _second = lock_production(config)

        // Act
        let rows = read_texts(config, lock_rows_sql)

        // Assert
        rows
        |> should
        |> be_equal(["lock_down applied dream"])
        |> or_fail_with("Expected only the first lock row")
      }),
      it("applies migrations while down is locked", fn() {
        use config <- with_test_database()
        // Arrange
        let _locked = lock_production(config)

        // Act
        let report = migrate(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "20260101090000-create_widgets",
              action: Up,
              outcome: Applied,
            ),
            Ran(
              migration: "20260102090000-add_widget_colors",
              action: Up,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected both migrations applied and no lock change")
      }),
      it("locks down only the database that it ran on", fn() {
        use locked_config <- with_test_database()
        use other_config <- with_test_database()
        // Arrange
        let _locked = lock_production(locked_config)
        let _applied_other =
          migrate(other_config, "test/fixtures/runs/order_both")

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
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)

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
      it("refuses down, and says why it was locked", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string(", reason \"production\"), so nothing was reverted")
        |> or_fail_with("Expected the reason of the lock in the refusal")
      }),
      it("says that down was refused as a conflict", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)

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
        let allowing_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> set_locked_down_allowed
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)

        // Act
        let report = run_revert(postgres(config), allowing_settings)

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
        let allowing_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> set_locked_down_allowed
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)
        let _allowed = run_revert(postgres(config), allowing_settings)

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
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)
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
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)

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
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)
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
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)
        let _unlocked =
          remove_down_lock(postgres(config), settings(), reason: None)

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
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _locked = lock_production(config)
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
      it("locks down again after an unlock", fn() {
        use config <- with_test_database()
        // Arrange
        let _locked = lock_production(config)
        let _unlocked = unlock_staging_copy(config)
        let _locked_again = lock_production(config)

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
