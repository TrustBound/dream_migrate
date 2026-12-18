//// Tests for applying migrations to a PostgreSQL database.

import dream_migrate/error.{
  AppliedRowsShareTimestamp, BlockedByFailedRun, DatabaseFault, NotFailed,
  OutOfOrder, PlanFault,
}
import dream_migrate/migration.{apply_migrations, repair_migration}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{Applied, Ran, Report, SharedTimestamp, Up}
import dream_migrate/settings.{
  allow_out_of_order, folder, lock_timeout_milliseconds, settings,
}
import dream_test/matchers.{
  be_equal, be_error, be_ok, be_some, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/contended_database.{SecondApply, contended_database}
import fixtures/database_rows.{
  cigogne_table, read_texts, run_setup_sql, run_setup_sql_after_upgrade,
  same_timestamp_row,
}
import fixtures/killed_run.{kill_run_during_migration, waiting_folder}
import fixtures/plan_inputs.{day_one}
import fixtures/test_database.{
  closed_port_config, out_of_range_port_config, server_config,
  with_named_test_database, with_test_database, zero_query_timeout_config,
}
import gleam/erlang/process.{new_subject, receive}
import gleam/int.{to_string}
import gleam/option.{None}
import matchers/extract_cause.{extract_cause}
import matchers/extract_database_failure.{extract_database_failure}
import matchers/extract_kind_name.{extract_kind_name}
import matchers/extract_message.{extract_message}
import matchers/extract_reason.{extract_reason}
import matchers/extract_split_hint.{extract_split_hint}
import matchers/extract_sql_state.{extract_sql_state}
import snippets/migrate_app.{migrate}
import snippets/repair_app.{repair_index}

const outcomes_sql = "SELECT outcome FROM _migration_history ORDER BY id"

const applied_sql = "SELECT name::text FROM _migrations ORDER BY createdAt"

fn settled_sql(id: Int) -> String {
  "SELECT outcome || ' ' || settled_by_next_run::text FROM _migration_history WHERE id = "
  <> to_string(id)
}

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
        |> be_equal(Report(
          ran: [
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
            Ran(
              migration: "repeatable/1_widget_kinds",
              action: Up,
              outcome: Applied,
            ),
            Ran(
              migration: "repeatable/2_widget_sizes",
              action: Up,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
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
        |> be_equal(Report(ran: [], down_lock: None))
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
          "applied", "applied", "applied", "applied", "applied", "applied",
          "applied", "applied",
        ])
        |> or_fail_with(
          "Expected six migrations and two repeatable files applied",
        )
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
    group("a row that a crashed run left running", [
      it("closes it as applied when the migration was recorded", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/crash")
        run_setup_sql_after_upgrade(
          config,
          "INSERT INTO _migration_history (action, migration, outcome) VALUES ('up', '20260101090000-create_widgets', 'running')",
        )
        let _second = migrate(config, "test/fixtures/runs/crash")

        // Act
        let row = read_texts(config, settled_sql(3))

        // Assert
        row
        |> should
        |> be_equal(["applied true"])
        |> or_fail_with("Expected row 3 closed as applied by the next run")
      }),
      it(
        "closes it as rolled back when a migration inside a transaction was not recorded",
        fn() {
          use config <- with_test_database()
          // Arrange
          run_setup_sql_after_upgrade(
            config,
            "INSERT INTO _migration_history (action, migration, outcome) VALUES ('up', '20260101090000-create_widgets', 'running')",
          )
          let _run = migrate(config, "test/fixtures/runs/crash")

          // Act
          let row = read_texts(config, settled_sql(1))

          // Assert
          row
          |> should
          |> be_equal(["rolled_back true"])
          |> or_fail_with(
            "Expected row 1 closed as rolled back by the next run",
          )
        },
      ),
      it(
        "closes it as failed when a migration outside a transaction was not recorded",
        fn() {
          use config <- with_test_database()
          // Arrange
          run_setup_sql_after_upgrade(
            config,
            "INSERT INTO _migration_history (action, migration, outcome) VALUES ('up', '20260102090000-index_widgets', 'running')",
          )
          let _run = migrate(config, "test/fixtures/runs/crash")

          // Act
          let row = read_texts(config, settled_sql(1))

          // Assert
          row
          |> should
          |> be_equal(["failed true"])
          |> or_fail_with("Expected row 1 closed as failed by the next run")
        },
      ),
      it("blocks the run after it closes a row as failed", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql_after_upgrade(
          config,
          "INSERT INTO _migration_history (action, migration, outcome) VALUES ('up', '20260102090000-index_widgets', 'running')",
        )

        // Act
        let report = migrate(config, "test/fixtures/runs/crash")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(BlockedByFailedRun(
            history_id: 1,
            migration: "20260102090000-index_widgets",
          )),
        )
        |> or_fail_with("Expected the run to be blocked by row 1")
      }),
      it("leaves its history row running when its process is killed", fn() {
        // The run's BEAM ends by a halt from dream_test/vm, which stands in
        // for a killed process. See test/fixtures/killed_run.gleam for why.
        use database_name <- with_named_test_database()
        // Arrange
        let config = server_config(database_name)
        let _killed = kill_run_during_migration(database_name)

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal(["running"])
        |> or_fail_with("Expected the row of the killed run to stay running")
      }),
      it("closes the row of a run whose process was killed, as failed", fn() {
        // The run's BEAM ends by a halt from dream_test/vm, which stands in
        // for a killed process. See test/fixtures/killed_run.gleam for why.
        use database_name <- with_named_test_database()
        // Arrange
        let config = server_config(database_name)
        let _killed = kill_run_during_migration(database_name)
        let _next = migrate(config, waiting_folder)

        // Act
        let row = read_texts(config, settled_sql(1))

        // Assert
        row
        |> should
        |> be_equal(["failed true"])
        |> or_fail_with("Expected the next run to close the row as failed")
      }),
    ]),
    group("two statements that must each run alone", [
      it("tells to put each statement in its own file", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let report = migrate(config, "test/fixtures/runs/two_indexes")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_split_hint()
        |> be_some()
        |> be_equal(
          "This file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
        )
        |> or_fail_with("Expected the split hint")
      }),
      it("records the run as rolled back", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/two_indexes")

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal(["applied", "rolled_back"])
        |> or_fail_with("Expected the second row rolled back")
      }),
      it("does not block the next run", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/two_indexes")

        // Act
        let report = migrate(config, "test/fixtures/runs/two_indexes")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_split_hint()
        |> be_some()
        |> be_equal(
          "This file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
        )
        |> or_fail_with("Expected the next run to try the file again")
      }),
      it(
        "applies the statements on the next run once each is in its own file",
        fn() {
          use config <- with_test_database()
          // Arrange
          let _first = migrate(config, "test/fixtures/runs/two_indexes")
          let _split = migrate(config, "test/fixtures/runs/two_indexes_split")

          // Act
          let applied = read_texts(config, applied_sql)

          // Assert
          applied
          |> should
          |> be_equal([
            "create_widgets",
            "index_widget_ids",
            "index_widget_colors",
          ])
          |> or_fail_with("Expected both split files applied")
        },
      ),
    ]),
    group("a migration outside a transaction", [
      it("builds an index concurrently and records it as applied", fn() {
        use config <- with_test_database()
        // Arrange
        let _run = migrate(config, "test/fixtures/runs/crash")

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal(["create_widgets", "index_widgets"])
        |> or_fail_with("Expected the index migration recorded as applied")
      }),
    ]),
    group("two runs at once", [
      it(
        "makes the second run give up with the lock error while the first holds the lock",
        fn() {
          use config <- with_test_database()
          // Arrange
          let results = new_subject()
          let second =
            SecondApply(
              settings: settings()
                |> folder("test/fixtures/runs/order_both")
                |> lock_timeout_milliseconds(200),
              results:,
            )
          let _first =
            apply_migrations(
              contended_database(config, second),
              settings() |> folder("test/fixtures/runs/order_both"),
            )

          // Act
          let second_run = receive(results, 10_000)

          // Assert
          second_run
          |> should
          |> be_ok()
          |> be_error()
          |> extract_database_failure()
          |> be_some()
          |> extract_sql_state()
          |> be_some()
          |> be_equal("55P03")
          |> or_fail_with("Expected the lock timeout to end the second run")
        },
      ),
      it("lets the first run apply every migration while a second waits", fn() {
        use config <- with_test_database()
        // Arrange
        let second =
          SecondApply(
            settings: settings()
              |> folder("test/fixtures/runs/order_both")
              |> lock_timeout_milliseconds(200),
            results: new_subject(),
          )
        let _first =
          apply_migrations(
            contended_database(config, second),
            settings() |> folder("test/fixtures/runs/order_both"),
          )

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal(["create_widgets", "add_widget_colors"])
        |> or_fail_with("Expected the first run to apply both migrations")
      }),
      it("runs each migration once when two runs contend for the lock", fn() {
        use config <- with_test_database()
        // Arrange
        let second =
          SecondApply(
            settings: settings()
              |> folder("test/fixtures/runs/order_both")
              |> lock_timeout_milliseconds(200),
            results: new_subject(),
          )
        let _first =
          apply_migrations(
            contended_database(config, second),
            settings() |> folder("test/fixtures/runs/order_both"),
          )

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal(["applied", "applied"])
        |> or_fail_with("Expected one history row for each migration")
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
    group("repairing a failed migration", [
      it("writes a repair row that points at the failed run", fn() {
        use config <- with_test_database()
        // Arrange
        let _failed = migrate(config, "test/fixtures/runs/failing_index")
        let _repaired = repair_index(config)

        // Act
        let row =
          read_texts(
            config,
            "SELECT action || ' ' || outcome || ' ' || repairs::text || ' ' || reason FROM _migration_history WHERE id = 3",
          )

        // Assert
        row
        |> should
        |> be_equal(["repair applied 2 dropped the half-built index by hand"])
        |> or_fail_with("Expected the repair row of row 2")
      }),
      it("changes no other row of the history", fn() {
        use config <- with_test_database()
        // Arrange
        let _failed = migrate(config, "test/fixtures/runs/failing_index")
        let _repaired = repair_index(config)

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal(["applied", "failed", "applied"])
        |> or_fail_with("Expected rows 1 and 2 as they were")
      }),
      it("lets the next run try the migration again", fn() {
        use config <- with_test_database()
        // Arrange
        let _failed = migrate(config, "test/fixtures/runs/failing_index")
        let _repaired = repair_index(config)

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
        |> or_fail_with("Expected the migration to run again")
      }),
      it("refuses to repair a migration that did not fail", fn() {
        use config <- with_test_database()
        // Arrange
        let _failed = migrate(config, "test/fixtures/runs/failing_index")

        // Act
        let repaired =
          repair_migration(
            postgres(config),
            settings(),
            migration: "20260101090000-create_widgets",
            reason: None,
          )

        // Assert
        repaired
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(NotFailed(migration: "20260101090000-create_widgets")),
        )
        |> or_fail_with("Expected NotFailed")
      }),
      it("refuses to repair a migration twice, and says who repaired it", fn() {
        use config <- with_test_database()
        // Arrange
        let _failed = migrate(config, "test/fixtures/runs/failing_index")
        let _repaired = repair_index(config)

        // Act
        let repaired = repair_index(config)

        // Assert
        repaired
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string(
          "20260102090000-index_widget_parts was already repaired by dream at ",
        )
        |> or_fail_with("Expected the name of the role that repaired it")
      }),
    ]),
    group("repeatable files", [
      it("runs a repeatable file once", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/repeatable_v1")

        // Act
        let report = migrate(config, "test/fixtures/runs/repeatable_v1")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(ran: [], down_lock: None))
        |> or_fail_with("Expected nothing to run the second time")
      }),
      it("runs a repeatable file again when it changed", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/repeatable_v1")

        // Act
        let report = migrate(config, "test/fixtures/runs/repeatable_v2")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(
          ran: [
            Ran(
              migration: "repeatable/1_widget_kinds",
              action: Up,
              outcome: Applied,
            ),
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected the changed file to run")
      }),
      it("keeps what a changed repeatable file wrote", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/repeatable_v1")
        let _second = migrate(config, "test/fixtures/runs/repeatable_v2")

        // Act
        let names = read_texts(config, "SELECT name FROM widget_kinds")

        // Assert
        names
        |> should
        |> be_equal(["Gear wheel"])
        |> or_fail_with("Expected the new name")
      }),
      it("changes nothing when a repeatable file is deleted", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/repeatable_v1")

        // Act
        let report = migrate(config, "test/fixtures/runs/repeatable_removed")

        // Assert
        report
        |> should
        |> be_ok()
        |> be_equal(Report(ran: [], down_lock: None))
        |> or_fail_with("Expected nothing to run")
      }),
      it(
        "rolls back a repeatable file that fails, and gives what the database said",
        fn() {
          use config <- with_test_database()
          // Arrange

          // Act
          let report = migrate(config, "test/fixtures/runs/repeatable_failing")

          // Assert
          report
          |> should
          |> be_error()
          |> extract_database_failure()
          |> be_some()
          |> extract_sql_state()
          |> be_some()
          |> be_equal("23502")
          |> or_fail_with("Expected a not-null violation")
        },
      ),
      it("records a repeatable file that failed as rolled back", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/repeatable_failing")

        // Act
        let outcomes = read_texts(config, outcomes_sql)

        // Assert
        outcomes
        |> should
        |> be_equal(["applied", "rolled_back"])
        |> or_fail_with("Expected the repeatable row rolled back")
      }),
      it("tries a failed repeatable file again on the next run", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/repeatable_failing")

        // Act
        let report = migrate(config, "test/fixtures/runs/repeatable_failing")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_database_failure()
        |> be_some()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("23502")
        |> or_fail_with("Expected the file to run and fail again")
      }),
    ]),
    group("migrations out of order", [
      it("refuses a migration older than the newest applied one", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/order_newer")

        // Act
        let report = migrate(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(OutOfOrder(
            newest_applied: "20260102090000-add_widget_colors",
          )),
        )
        |> or_fail_with("Expected create_widgets to be refused")
      }),
      it("names the newest applied migration with its timestamp", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/order_newer")

        // Act
        let report = migrate(config, "test/fixtures/runs/order_both")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/runs/order_both/20260101090000-create_widgets.sql: is older than the newest applied migration, 20260102090000-add_widget_colors. Give it a new timestamp, or allow out of order",
        )
        |> or_fail_with("Expected the message of a real run")
      }),
      it("applies it when out of order is allowed", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/order_newer")

        // Act
        let report =
          apply_migrations(
            postgres(config),
            settings()
              |> folder("test/fixtures/runs/order_both")
              |> allow_out_of_order,
          )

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
          ],
          down_lock: None,
        ))
        |> or_fail_with("Expected create_widgets to run")
      }),
      it("records that it ran out of order, after which migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/order_newer")
        let _second =
          apply_migrations(
            postgres(config),
            settings()
              |> folder("test/fixtures/runs/order_both")
              |> allow_out_of_order,
          )

        // Act
        let row =
          read_texts(
            config,
            "SELECT out_of_order::text || ' ' || newest_applied FROM _migration_history WHERE id = 2",
          )

        // Assert
        row
        |> should
        |> be_equal(["true 20260102090000-add_widget_colors"])
        |> or_fail_with(
          "Expected the out of order mark and the newest applied migration",
        )
      }),
      it("records an in-order migration without the mark", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let _first = migrate(config, "test/fixtures/runs/order_both")
        let rows =
          read_texts(
            config,
            "SELECT out_of_order::text FROM _migration_history ORDER BY id",
          )

        // Assert
        rows
        |> should
        |> be_equal(["false", "false"])
        |> or_fail_with("Expected no out of order mark")
      }),
    ]),
    group("a run that cannot start", [
      it("calls a port out of range a config that is not valid", fn() {
        // Act
        let report =
          migrate(out_of_range_port_config(), "test/fixtures/sample_migrations")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("invalid")
        |> or_fail_with("Expected an invalid error")
      }),
      it("says the pool could not start for a port out of range", fn() {
        // Act
        let report =
          migrate(out_of_range_port_config(), "test/fixtures/sample_migrations")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "could not start the database pool: invalid: the config is not valid: the port 70000 is not in 1 to 65535",
        )
        |> or_fail_with("Expected the pool to say why it did not start")
      }),
      it("calls a query timeout of 0 a config that is not valid", fn() {
        // Act
        let report =
          migrate(
            zero_query_timeout_config(),
            "test/fixtures/sample_migrations",
          )

        // Assert
        report
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("invalid")
        |> or_fail_with("Expected an invalid error")
      }),
      it("says the pool could not start for a query timeout of 0", fn() {
        // Act
        let report =
          migrate(
            zero_query_timeout_config(),
            "test/fixtures/sample_migrations",
          )

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "could not start the database pool: invalid: the config is not valid: the query timeout of 0 milliseconds is below 1",
        )
        |> or_fail_with("Expected the pool to say why it did not start")
      }),
      it("says it could not connect when the server cannot be reached", fn() {
        // Act
        let report =
          migrate(closed_port_config(), "test/fixtures/sample_migrations")

        // Assert
        report
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("could not connect to the database: ")
        |> or_fail_with("Expected the connect failure")
      }),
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
