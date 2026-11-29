//// Tests for reverting the newest applied migration of a PostgreSQL
//// database.

import dream_migrate/error.{
  AppliedFileMissing, BlockedByFailedRun, ChangedAfterApplied, FileFault,
  MissingDownSection, PlanFault,
}
import dream_migrate/migration.{
  apply_migrations, revert_migration, validate_migrations,
}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{Applied, ChangedFile, Down, Ran, Report, Validation}
import dream_migrate/settings.{
  accept_changed_files, allow_missing_down, folder, settings,
}
import dream_test/matchers.{
  be_equal, be_error, be_ok, be_some, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{read_texts, run_setup_sql}
import fixtures/test_database.{with_test_database}
import gleam/option.{None}
import matchers/extract_cause.{extract_cause}
import matchers/extract_database_failure.{extract_database_failure}
import matchers/extract_reason.{extract_reason}
import matchers/extract_sql_state.{extract_sql_state}
import snippets/migrate_app.{migrate}
import snippets/revert_app.{revert}

const newest_row_sql =
  "SELECT action || ' ' || outcome || ' ' || migration FROM _migration_history ORDER BY id DESC LIMIT 1"

const accepted_sql =
  "SELECT action || ' ' || accepted_changed_file::text FROM _migration_history ORDER BY id DESC LIMIT 1"

const colors_hash_sql =
  "SELECT sha256::text FROM _migrations WHERE name = 'add_widget_colors'"

const change_colors_hash_sql =
  "UPDATE _migrations SET sha256 = '0000000000000000000000000000000000000000000000000000000000000000' WHERE name = 'add_widget_colors'"

const outcomes_sql = "SELECT outcome FROM _migration_history ORDER BY id"

const applied_sql = "SELECT name::text FROM _migrations ORDER BY createdAt"

const tables_sql =
  "SELECT tablename::text FROM pg_tables WHERE tablename LIKE 'widget%' ORDER BY tablename"

const indexes_sql =
  "SELECT indexname::text FROM pg_indexes WHERE tablename = 'widgets'"

pub fn tests() -> TestSuite {
  describe("reverting a migration", [
    group("a migration that runs in a transaction", [
      it("reverts the newest applied migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")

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
      it("undoes what the migration did", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _reverted = revert(config, "test/fixtures/runs/order_both")

        // Act
        let tables = read_texts(config, tables_sql)

        // Assert
        tables
        |> should
        |> be_equal(["widgets"])
        |> or_fail_with("Expected the widget_colors table to be dropped")
      }),
      it("removes the record of the reverted migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _reverted = revert(config, "test/fixtures/runs/order_both")

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal(["create_widgets"])
        |> or_fail_with("Expected only create_widgets to stay applied")
      }),
      it("logs the revert as a down row", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _reverted = revert(config, "test/fixtures/runs/order_both")

        // Act
        let row = read_texts(config, newest_row_sql)

        // Assert
        row
        |> should
        |> be_equal(["down applied 20260102090000-add_widget_colors"])
        |> or_fail_with("Expected an applied down row")
      }),
      it("reverts the migration before it on the next run", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _reverted = revert(config, "test/fixtures/runs/order_both")

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "20260101090000-create_widgets",
              action: Down,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected create_widgets to be reverted")
      }),
      it("reverts nothing when no migration is applied", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(ran: [], down_lock: None))
        |> or_fail_with("Expected nothing to revert")
      }),
    ]),
    group("a migration that runs outside a transaction", [
      it("reverts it outside a transaction", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/crash")

        // Act
        let report = revert(config, "test/fixtures/runs/crash")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "20260102090000-index_widgets",
              action: Down,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected index_widgets to be reverted")
      }),
      it("undoes what the migration did", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/crash")
        let _reverted = revert(config, "test/fixtures/runs/crash")

        // Act
        let indexes = read_texts(config, indexes_sql)

        // Assert
        indexes
        |> should
        |> be_equal([])
        |> or_fail_with("Expected the widgets_id_index to be dropped")
      }),
      it("logs the revert as a down row", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/crash")
        let _reverted = revert(config, "test/fixtures/runs/crash")

        // Act
        let row = read_texts(config, newest_row_sql)

        // Assert
        row
        |> should
        |> be_equal(["down applied 20260102090000-index_widgets"])
        |> or_fail_with("Expected an applied down row")
      }),
      it("removes the record of the reverted migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/crash")
        let _reverted = revert(config, "test/fixtures/runs/crash")

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal(["create_widgets"])
        |> or_fail_with("Expected only create_widgets to stay applied")
      }),
    ]),
    group("repeatable files", [
      it("reverts the newest migration and leaves repeatable files", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/repeatable_v1")

        // Act
        let report = revert(config, "test/fixtures/runs/repeatable_v1")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "20260101090000-create_widget_kinds",
              action: Down,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected only create_widget_kinds to be reverted")
      }),
    ]),
    group("a revert that fails", [
      it("gives what the database said", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/failing_down")

        // Act
        let report = revert(config, "test/fixtures/runs/failing_down")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_database_failure()
        |> be_some()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("22012")
        |> or_fail_with("Expected a division by zero")
      }),
      it("keeps the migration applied", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/failing_down")
        let _reverted = revert(config, "test/fixtures/runs/failing_down")

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal(["create_widgets"])
        |> or_fail_with("Expected create_widgets to stay applied")
      }),
      it("logs the down row as rolled back", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/failing_down")
        let _reverted = revert(config, "test/fixtures/runs/failing_down")

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal(["applied", "rolled_back"])
        |> or_fail_with("Expected an applied row and a rolled back row")
      }),
    ]),
    group("a migration whose file changed after it was applied", [
      it("reverts it when changed files are accepted", fn() {
        use config <- with_test_database()
        // Arrange
        let accepting_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> accept_changed_files
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(config, change_colors_hash_sql)

        // Act
        let report = revert_migration(postgres(config), accepting_settings)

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
      it("logs that the changed file was accepted", fn() {
        use config <- with_test_database()
        // Arrange
        let accepting_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> accept_changed_files
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(config, change_colors_hash_sql)
        let _reverted = revert_migration(postgres(config), accepting_settings)

        // Act
        let row = read_texts(config, accepted_sql)

        // Assert
        row
        |> should
        |> be_equal(["down true"])
        |> or_fail_with("Expected the down row to say the file was accepted")
      }),
      it("logs a revert of an unchanged file without the mark", fn() {
        use config <- with_test_database()
        // Arrange
        let accepting_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> accept_changed_files
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        let _reverted = revert_migration(postgres(config), accepting_settings)

        // Act
        let row = read_texts(config, accepted_sql)

        // Assert
        row
        |> should
        |> be_equal(["down false"])
        |> or_fail_with("Expected the down row to have no mark")
      }),
      it("applies the file with its new hash on the next run", fn() {
        use config <- with_test_database()
        // Arrange
        let accepting_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> accept_changed_files
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(config, change_colors_hash_sql)
        let _reverted = revert_migration(postgres(config), accepting_settings)
        let _applied_again = migrate(config, "test/fixtures/runs/order_both")

        // Act
        let hash = read_texts(config, colors_hash_sql)

        // Assert
        hash
        |> should
        |> be_equal([
          "bbe424edb4ab809df1818f137cdfc798bb216635e7120ce765dd4b9a7c824931",
        ])
        |> or_fail_with("Expected the hash of the file now")
      }),
      it("refuses to migrate it even when changed files are accepted", fn() {
        use config <- with_test_database()
        // Arrange
        let accepting_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> accept_changed_files
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(config, change_colors_hash_sql)

        // Act
        let report = apply_migrations(postgres(config), accepting_settings)

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(ChangedAfterApplied(
            applied_sha256: "0000000000000000000000000000000000000000000000000000000000000000",
            file_sha256: "bbe424edb4ab809df1818f137cdfc798bb216635e7120ce765dd4b9a7c824931",
          )),
        )
        |> or_fail_with("Expected the changed file with both hashes")
      }),
      it("reports it in a check even when changed files are accepted", fn() {
        use config <- with_test_database()
        // Arrange
        let accepting_settings =
          settings()
          |> folder("test/fixtures/runs/order_both")
          |> accept_changed_files
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(config, change_colors_hash_sql)

        // Act
        let validation =
          validate_migrations(postgres(config), accepting_settings)

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [
              ChangedFile(
                migration: "20260102090000-add_widget_colors",
                applied_sha256: "0000000000000000000000000000000000000000000000000000000000000000",
                file_sha256: "bbe424edb4ab809df1818f137cdfc798bb216635e7120ce765dd4b9a7c824931",
              ),
            ],
            missing: [],
            out_of_order: [],
            shared_timestamps: [],
          ),
        )
        |> or_fail_with("Expected the changed file in the check")
      }),
    ]),
    group("a revert that is refused", [
      it("refuses a migration that has no down section", fn() {
        use config <- with_test_database()
        // Arrange
        let missing_down_settings =
          settings()
          |> folder("test/fixtures/folders/missing_down")
          |> allow_missing_down
        let _applied = apply_migrations(postgres(config), missing_down_settings)

        // Act
        let report = revert_migration(postgres(config), missing_down_settings)

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(FileFault(MissingDownSection))
        |> or_fail_with("Expected a missing down section")
      }),
      it("refuses a migration whose file changed, with both hashes", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(config, change_colors_hash_sql)

        // Act
        let report = revert(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(ChangedAfterApplied(
            applied_sha256: "0000000000000000000000000000000000000000000000000000000000000000",
            file_sha256: "bbe424edb4ab809df1818f137cdfc798bb216635e7120ce765dd4b9a7c824931",
          )),
        )
        |> or_fail_with("Expected the changed file with both hashes")
      }),
      it("refuses a migration whose file is missing", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")

        // Act
        let report = revert(config, "test/fixtures/runs/repeatable_removed")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(AppliedFileMissing(
            migration: "20260102090000-add_widget_colors",
            folder: "test/fixtures/runs/repeatable_removed",
          )),
        )
        |> or_fail_with("Expected the missing file of add_widget_colors")
      }),
      it("refuses while a failed migration is not repaired", fn() {
        use config <- with_test_database()
        // Arrange
        let _failed = migrate(config, "test/fixtures/runs/failing_index")

        // Act
        let report = revert(config, "test/fixtures/runs/failing_index")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(BlockedByFailedRun(
            history_id: 2,
            migration: "20260102090000-index_widget_parts",
          )),
        )
        |> or_fail_with("Expected the revert to be blocked by row 2")
      }),
    ]),
  ])
}
