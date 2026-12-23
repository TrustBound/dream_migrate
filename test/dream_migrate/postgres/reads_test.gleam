//// Tests for reading the applied migrations and the history, on the
//// PostgreSQL test server.

import dream_migrate/database.{AppliedMigration, HistoryRow}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{
  Applied, Down, Failed, LockDown, Repair, RolledBack, Running, UnlockDown, Up,
}
import dream_test/matchers.{
  be_equal, be_error, be_ok, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{
  full_history_rows, insert_history_row, run_setup_sql, with_connection_to,
  with_upgraded_connection,
}
import fixtures/plan_inputs.{create_widgets, day_one, stored_row}
import fixtures/test_database.{with_test_database}
import gleam/option.{None, Some}
import gleam/time/timestamp.{from_unix_seconds}
import matchers/extract_applied_without_times.{extract_applied_without_times}
import matchers/extract_failure_message.{extract_message}
import matchers/extract_history_without_times.{extract_history_without_times}

pub fn tests() -> TestSuite {
  describe("reading the tables of Dream Migrate", [
    group("applied migrations", [
      it("reads no applied migration on a database with no tables yet", fn() {
        use config <- with_test_database()
        use connection <- with_connection_to(config)
        // Act
        let applied = postgres(config).read_applied(connection)

        // Assert
        applied
        |> should
        |> be_ok()
        |> be_equal([])
        |> or_fail_with("Expected no applied migration")
      }),
      it("reads an applied migration with its name, hash and timestamp", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        run_setup_sql(
          config,
          "INSERT INTO _migrations (name, sha256, createdAt) VALUES ('create_widgets', '261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35', '2026-01-01 09:00:00')",
        )

        // Act
        let applied = postgres(config).read_applied(connection)

        // Assert
        applied
        |> should
        |> be_ok()
        |> extract_applied_without_times()
        |> be_equal([
          AppliedMigration(
            name: "create_widgets",
            sha256: create_widgets().sha256,
            created_at: day_one(),
            applied_at: from_unix_seconds(0),
          ),
        ])
        |> or_fail_with("Expected create_widgets, applied")
      }),
      it(
        "reads rows that share a timestamp in the order they were applied",
        fn() {
          use config <- with_test_database()
          // Arrange
          run_setup_sql(
            config,
            "CREATE TABLE _migrations (id integer PRIMARY KEY GENERATED ALWAYS AS IDENTITY, name varchar(255) NOT NULL, sha256 varchar(64) NOT NULL, createdAt timestamp NOT NULL, appliedAt timestamp NOT NULL DEFAULT now());
INSERT INTO _migrations (id, name, sha256, createdAt) OVERRIDING SYSTEM VALUE VALUES (2, 'second', 'c3ffe34260e03fe770872d9a6588da08bb8ef9dec7377b32e9460e8d26dc3743', '2026-01-01 09:00:00');
INSERT INTO _migrations (id, name, sha256, createdAt) OVERRIDING SYSTEM VALUE VALUES (1, 'first', '261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35', '2026-01-01 09:00:00');",
          )
          use connection <- with_connection_to(config)

          // Act
          let applied = postgres(config).read_applied(connection)

          // Assert
          applied
          |> should
          |> be_ok()
          |> extract_applied_without_times()
          |> be_equal([
            AppliedMigration(
              name: "first",
              sha256: "261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35",
              created_at: day_one(),
              applied_at: from_unix_seconds(0),
            ),
            AppliedMigration(
              name: "second",
              sha256: "c3ffe34260e03fe770872d9a6588da08bb8ef9dec7377b32e9460e8d26dc3743",
              created_at: day_one(),
              applied_at: from_unix_seconds(0),
            ),
          ])
          |> or_fail_with("Expected the rows in id order")
        },
      ),
    ]),
    group("the history", [
      it("reads no history on a database with no tables yet", fn() {
        use config <- with_test_database()
        use connection <- with_connection_to(config)
        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> be_equal([])
        |> or_fail_with("Expected no history")
      }),
      it("reads every field of a history row", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        run_setup_sql(config, full_history_rows)

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(..stored_row(), sha256: None, outcome: Failed),
          HistoryRow(
            ..stored_row(),
            id: 2,
            sql_state: Some("22012"),
            error: Some("division by zero"),
            reason: Some("fixed by hand"),
            repairs: Some(1),
            out_of_order: True,
            newest_applied: Some("20260102090000-add_widget_color"),
            accepted_changed_file: True,
            settled_by_next_run: True,
          ),
        ])
        |> or_fail_with("Expected both rows with every field")
      }),
      it("reads every action of the history", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let widgets = Some("20260101090000-create_widgets")
        insert_history_row(Up, widgets, Applied, connection)
        insert_history_row(Down, widgets, Applied, connection)
        insert_history_row(Repair, widgets, Applied, connection)
        insert_history_row(LockDown, None, Applied, connection)
        insert_history_row(UnlockDown, None, Applied, connection)

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(..stored_row(), sha256: None),
          HistoryRow(..stored_row(), id: 2, action: Down, sha256: None),
          HistoryRow(..stored_row(), id: 3, action: Repair, sha256: None),
          HistoryRow(
            ..stored_row(),
            id: 4,
            action: LockDown,
            migration: None,
            sha256: None,
          ),
          HistoryRow(
            ..stored_row(),
            id: 5,
            action: UnlockDown,
            migration: None,
            sha256: None,
          ),
        ])
        |> or_fail_with("Expected the five actions")
      }),
      it("reads every outcome of the history", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let widgets = Some("20260101090000-create_widgets")
        insert_history_row(Up, widgets, Running, connection)
        insert_history_row(Up, widgets, Applied, connection)
        insert_history_row(Up, widgets, RolledBack, connection)
        insert_history_row(Up, widgets, Failed, connection)

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(..stored_row(), sha256: None, outcome: Running),
          HistoryRow(..stored_row(), id: 2, sha256: None),
          HistoryRow(..stored_row(), id: 3, sha256: None, outcome: RolledBack),
          HistoryRow(..stored_row(), id: 4, sha256: None, outcome: Failed),
        ])
        |> or_fail_with("Expected the four outcomes")
      }),
      it("refuses a history action that it does not know", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        run_setup_sql(
          config,
          "ALTER TABLE _migration_history DROP CONSTRAINT _migration_history_action_check; INSERT INTO _migration_history (action, migration, outcome) VALUES ('sideways', 'x', 'applied')",
        )

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("not a history action: sideways")
        |> or_fail_with("Expected the unknown action to be named")
      }),
      it("refuses a history outcome that it does not know", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        run_setup_sql(
          config,
          "ALTER TABLE _migration_history DROP CONSTRAINT _migration_history_outcome_check; INSERT INTO _migration_history (action, migration, outcome) VALUES ('up', 'x', 'lost')",
        )

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("not a history outcome: lost")
        |> or_fail_with("Expected the unknown outcome to be named")
      }),
    ]),
  ])
}
