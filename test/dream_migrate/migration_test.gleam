//// Tests for applying migrations to a PostgreSQL database.

import dream_migrate/error.{
  AppliedRowsShareTimestamp, BlockedByFailedRun, DatabaseFault, PlanFault,
}
import dream_migrate/report.{Applied, Ran, Report, SharedTimestamp, Up}
import dream_test/matchers.{
  be_equal, be_error, be_ok, be_some, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{
  cigogne_table, read_texts, run_setup_sql, same_timestamp_row,
}
import fixtures/plan_inputs.{day_one}
import fixtures/test_database.{closed_port_config, with_test_database}
import matchers/extract_cause.{extract_cause}
import matchers/extract_database_failure.{extract_database_failure}
import matchers/extract_kind_name.{extract_kind_name}
import matchers/extract_message.{extract_message}
import matchers/extract_reason.{extract_reason}
import matchers/extract_sql_state.{extract_sql_state}
import snippets/migrate_app.{migrate}

const outcomes_sql = "SELECT outcome FROM _migration_history ORDER BY id"

const applied_sql = "SELECT name::text FROM _migrations ORDER BY createdAt"

const tables_sql =
  "SELECT tablename::text FROM pg_tables WHERE tablename LIKE 'widget%' ORDER BY tablename"

pub fn tests() -> TestSuite {
  describe("applying migrations", [
    group("pending migrations", [
      it("applies every pending migration in order", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let report = migrate(config, "test/fixtures/sample_migrations")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(
          Report(ran: [
            Ran(
              migration: "20260101090000-create_widgets",
              action: Up,
              outcome: Applied,
            ),
            Ran(
              migration: "20260102090000-add_widget_color",
              action: Up,
              outcome: Applied,
            ),
            Ran(
              migration: "20260103090000-index_widget_color",
              action: Up,
              outcome: Applied,
            ),
            Ran(
              migration: "20260104090000-add_widget_price",
              action: Up,
              outcome: Applied,
            ),
            Ran(
              migration: "20260105090000-count_widget_orders",
              action: Up,
              outcome: Applied,
            ),
            Ran(
              migration: "20260106090000-create_widget_kinds",
              action: Up,
              outcome: Applied,
            ),
          ]),
        )
        |> or_fail_with("Expected the six migrations, in order")
      }),
      it("applies nothing when every migration is applied", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/sample_migrations")

        // Act
        let report = migrate(config, "test/fixtures/sample_migrations")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(ran: []))
        |> or_fail_with("Expected nothing to apply")
      }),
      it("records each applied migration in the history", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/sample_migrations")

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal([
          "applied",
          "applied",
          "applied",
          "applied",
          "applied",
          "applied",
        ])
        |> or_fail_with("Expected six applied rows")
      }),
    ]),
    group("a migration that fails inside a transaction", [
      it("gives what the database said", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let report = migrate(config, "test/fixtures/runs/failing")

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
      it("keeps the history row of the migration that rolled back", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/failing")

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal(["applied", "rolled_back"])
        |> or_fail_with("Expected an applied row and a rolled back row")
      }),
      it("leaves nothing of the migration that rolled back", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/failing")

        // Act
        let tables = read_texts(config, tables_sql)

        // Assert
        tables
        |> should
        |> be_equal(["widgets"])
        |> or_fail_with("Expected only the widgets table")
      }),
      it("keeps the migrations before it applied", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/failing")

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal(["create_widgets"])
        |> or_fail_with("Expected create_widgets to stay applied")
      }),
      it("tries it again on the next run", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/failing")

        // Act
        let report = migrate(config, "test/fixtures/runs/failing")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_database_failure()
        |> be_some()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("22012")
        |> or_fail_with("Expected the migration to run and fail again")
      }),
    ]),
    group("a migration that fails outside a transaction", [
      it("gives what the database said", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let report = migrate(config, "test/fixtures/runs/failing_index")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_database_failure()
        |> be_some()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("42P01")
        |> or_fail_with("Expected an undefined table")
      }),
      it("blocks every later run until it is repaired", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/failing_index")

        // Act
        let report = migrate(config, "test/fixtures/runs/failing_index")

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
        |> or_fail_with("Expected the run to be blocked by row 2")
      }),
      it("says when its SQL was applied but not recorded", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let report = migrate(config, "test/fixtures/runs/not_recorded")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("the SQL was applied, but it was not recorded")
        |> or_fail_with("Expected the not recorded message")
      }),
      it("blocks every later run when its SQL was not recorded", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/not_recorded")

        // Act
        let report = migrate(config, "test/fixtures/runs/not_recorded")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(BlockedByFailedRun(
            history_id: 2,
            migration: "20260102090000-take_the_timestamp",
          )),
        )
        |> or_fail_with("Expected the run to be blocked by row 2")
      }),
    ]),
    group("a database that cannot be upgraded", [
      it(
        "refuses to run when applied migrations share a timestamp, and names them",
        fn() {
          use config <- with_test_database()
          // Arrange
          run_setup_sql(config, cigogne_table <> same_timestamp_row)

          // Act
          let report = migrate(config, "test/fixtures/sample_migrations")

          // Assert
          report
          |> should
          |> be_error()
          |> extract_cause()
          |> extract_reason()
          |> be_equal(
            DatabaseFault(
              AppliedRowsShareTimestamp([
                SharedTimestamp(created_at: day_one(), names: [
                  "create_widgets", "add_widget_color",
                ]),
              ]),
            ),
          )
          |> or_fail_with("Expected the two rows of one timestamp")
        },
      ),
      it("gives what the database said when it cannot upgrade the tables", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, "CREATE TABLE _migrations (name text)")

        // Act
        let report = migrate(config, "test/fixtures/sample_migrations")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_database_failure()
        |> be_some()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("42703")
        |> or_fail_with("Expected an undefined column")
      }),
    ]),
    group("a run that cannot start", [
      it("says the database is unavailable when it cannot connect", fn() {
        // Act
        let report =
          migrate(closed_port_config(), "test/fixtures/sample_migrations")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("unavailable")
        |> or_fail_with("Expected an unavailable error")
      }),
    ]),
  ])
}
