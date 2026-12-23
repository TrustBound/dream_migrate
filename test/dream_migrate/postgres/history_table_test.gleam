//// Tests for the history table and the rules that PostgreSQL enforces on
//// it, on the PostgreSQL test server.

import dream_migrate/postgres.{postgres}
import dream_test/matchers.{be_equal, be_error, be_some, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{
  close_row, read_texts, run_checked_sql, run_setup_sql, running_row,
  with_connection_to,
}
import fixtures/test_database.{with_test_database}
import matchers/extract_postgres_state.{extract_postgres_state}

pub fn tests() -> TestSuite {
  describe("the history table", [
    group("making it", [
      it("makes the history table", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let columns =
          read_texts(
            config,
            "SELECT column_name::text FROM information_schema.columns WHERE table_name = '_migration_history' ORDER BY ordinal_position",
          )

        // Assert
        columns
        |> should
        |> be_equal([
          "id", "action", "migration", "sha256", "started_at", "finished_at",
          "done_by", "outcome", "sql_state", "error", "reason", "repairs",
          "out_of_order", "newest_applied", "accepted_changed_file",
          "settled_by_next_run",
        ])
        |> or_fail_with("Expected the columns of _migration_history")
      }),
      it("keeps the history when the tables are upgraded again", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = with_connection_to(config, postgres(config).upgrade_tables)
        run_setup_sql(config, running_row)
        let _second =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let outcomes =
          read_texts(config, "SELECT outcome FROM _migration_history")

        // Assert
        outcomes
        |> should
        |> be_equal(["running"])
        |> or_fail_with("Expected the row to stay")
      }),
    ]),
    group("closing a row once", [
      it("closes a running row", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)
        run_setup_sql(config, running_row <> close_row)

        // Act
        let outcomes =
          read_texts(config, "SELECT outcome FROM _migration_history")

        // Assert
        outcomes
        |> should
        |> be_equal(["applied"])
        |> or_fail_with("Expected the row to be closed as applied")
      }),
      it("refuses to change a row that is closed", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)
        run_setup_sql(config, running_row <> close_row)

        // Act
        let changed =
          run_checked_sql(
            config,
            "UPDATE _migration_history SET outcome = 'failed' WHERE id = 1",
          )

        // Assert
        changed
        |> should
        |> be_error()
        |> extract_postgres_state()
        |> be_some()
        |> be_equal("P0001")
        |> or_fail_with("Expected the trigger to refuse a second update")
      }),
      it("refuses to leave a row running when it is changed", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)
        run_setup_sql(config, running_row)

        // Act
        let changed =
          run_checked_sql(
            config,
            "UPDATE _migration_history SET reason = 'later' WHERE id = 1",
          )

        // Assert
        changed
        |> should
        |> be_error()
        |> extract_postgres_state()
        |> be_some()
        |> be_equal("P0001")
        |> or_fail_with(
          "Expected the trigger to refuse an update that stays running",
        )
      }),
      it("refuses to delete a row", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)
        run_setup_sql(config, running_row <> close_row)

        // Act
        let deleted =
          run_checked_sql(config, "DELETE FROM _migration_history WHERE id = 1")

        // Assert
        deleted
        |> should
        |> be_error()
        |> extract_postgres_state()
        |> be_some()
        |> be_equal("P0001")
        |> or_fail_with("Expected the trigger to refuse a delete")
      }),
      it("refuses to empty the history", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)
        run_setup_sql(config, running_row <> close_row)

        // Act
        let emptied = run_checked_sql(config, "TRUNCATE _migration_history")

        // Assert
        emptied
        |> should
        |> be_error()
        |> extract_postgres_state()
        |> be_some()
        |> be_equal("P0001")
        |> or_fail_with("Expected the trigger to refuse a truncate")
      }),
    ]),
    group("what a row must name", [
      it("refuses a migration row that names no migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let inserted =
          run_checked_sql(
            config,
            "INSERT INTO _migration_history (action, outcome) VALUES ('up', 'running')",
          )

        // Assert
        inserted
        |> should
        |> be_error()
        |> extract_postgres_state()
        |> be_some()
        |> be_equal("23514")
        |> or_fail_with("Expected the check to refuse the row")
      }),
      it("refuses a lock row that names a migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let inserted =
          run_checked_sql(
            config,
            "INSERT INTO _migration_history (action, migration, outcome) VALUES ('lock_down', '20260101090000-create_widgets', 'applied')",
          )

        // Assert
        inserted
        |> should
        |> be_error()
        |> extract_postgres_state()
        |> be_some()
        |> be_equal("23514")
        |> or_fail_with("Expected the check to refuse the row")
      }),
    ]),
  ])
}
