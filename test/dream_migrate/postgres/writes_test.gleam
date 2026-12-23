//// Tests for starting and closing runs in the history, on the PostgreSQL
//// test server.

import dream_migrate/database.{HistoryRow, NewRun, RunEnd}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{
  Applied, Down, Failed, LockDown, Repair, RolledBack, Running, UnlockDown,
}
import dream_test/matchers.{be_equal, be_error, be_ok, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{with_upgraded_connection}
import fixtures/plan_inputs.{division_by_zero, new_up_run, stored_row}
import fixtures/test_database.{with_test_database}
import gleam/option.{None, Some}
import matchers/extract_done_by.{extract_done_by}
import matchers/extract_history_without_times.{extract_history_without_times}
import matchers/extract_sql_state.{extract_sql_state}

pub fn tests() -> TestSuite {
  describe("writing the history", [
    group("the history", [
      it("starts a run as a running row and gives its id", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Act
        let id = postgres(config).start_run(new_up_run(), connection)

        // Assert
        id
        |> should
        |> be_ok()
        |> be_equal(1)
        |> or_fail_with("Expected the id 1")
      }),
      it("keeps every field of a running row", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let _id = postgres(config).start_run(new_up_run(), connection)

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(..stored_row(), finished_at: None, outcome: Running),
        ])
        |> or_fail_with("Expected one running row")
      }),
      it("closes a run with what the database said", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let _id = postgres(config).start_run(new_up_run(), connection)
        let _closed =
          postgres(config).finish_run(
            RunEnd(
              id: 1,
              outcome: Failed,
              failure: Some(division_by_zero()),
              settled_by_next_run: True,
            ),
            connection,
          )

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(
            ..stored_row(),
            outcome: Failed,
            sql_state: Some("22012"),
            error: Some("division by zero"),
            settled_by_next_run: True,
          ),
        ])
        |> or_fail_with("Expected a failed row with the SQLSTATE and error")
      }),
      it("writes a repair row closed at once", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let _failed = postgres(config).start_run(new_up_run(), connection)
        let _repair =
          postgres(config).start_run(
            NewRun(
              ..new_up_run(),
              action: Repair,
              outcome: Applied,
              reason: Some("fixed by hand"),
              repairs: Some(1),
              out_of_order: True,
              newest_applied: Some("20260102090000-add_widget_color"),
              accepted_changed_file: True,
            ),
            connection,
          )

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(..stored_row(), finished_at: None, outcome: Running),
          HistoryRow(
            ..stored_row(),
            id: 2,
            action: Repair,
            reason: Some("fixed by hand"),
            repairs: Some(1),
            out_of_order: True,
            newest_applied: Some("20260102090000-add_widget_color"),
            accepted_changed_file: True,
          ),
        ])
        |> or_fail_with("Expected the repair row, closed")
      }),
      it("keeps a down row that rolled back", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let _id =
          postgres(config).start_run(
            NewRun(..new_up_run(), action: Down, outcome: RolledBack),
            connection,
          )

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(..stored_row(), action: Down, outcome: RolledBack),
        ])
        |> or_fail_with("Expected a rolled back down row")
      }),
      it("keeps a lock row and an unlock row", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let lock_run =
          NewRun(
            ..new_up_run(),
            action: LockDown,
            migration: None,
            sha256: None,
            outcome: Applied,
          )
        let _lock = postgres(config).start_run(lock_run, connection)
        let _unlock =
          postgres(config).start_run(
            NewRun(..lock_run, action: UnlockDown),
            connection,
          )

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(
            ..stored_row(),
            action: LockDown,
            migration: None,
            sha256: None,
          ),
          HistoryRow(
            ..stored_row(),
            id: 2,
            action: UnlockDown,
            migration: None,
            sha256: None,
          ),
        ])
        |> or_fail_with("Expected the lock row and the unlock row")
      }),
      it("writes a closed lock row and gives who wrote it", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Act
        let written =
          postgres(config).write_lock_row(
            LockDown,
            Some("production"),
            connection,
          )

        // Assert
        written
        |> should
        |> be_ok()
        |> extract_done_by()
        |> be_equal("dream")
        |> or_fail_with("Expected the lock row to be written by dream")
      }),
      it("keeps the reason of a lock row that it wrote", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let _written =
          postgres(config).write_lock_row(
            UnlockDown,
            Some("restored"),
            connection,
          )

        // Act
        let history = postgres(config).read_history(connection)

        // Assert
        history
        |> should
        |> be_ok()
        |> extract_history_without_times()
        |> be_equal([
          HistoryRow(
            ..stored_row(),
            action: UnlockDown,
            migration: None,
            sha256: None,
            reason: Some("restored"),
          ),
        ])
        |> or_fail_with("Expected one closed unlock row with its reason")
      }),
      it("refuses to close a run that does not exist", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Act
        let closed =
          postgres(config).finish_run(
            RunEnd(
              id: 99,
              outcome: Applied,
              failure: None,
              settled_by_next_run: False,
            ),
            connection,
          )

        // Assert
        closed
        |> should
        |> be_error()
        |> extract_sql_state()
        |> be_equal(None)
        |> or_fail_with("Expected no row 99")
      }),
      it("refuses to close a run twice", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let end =
          RunEnd(
            id: 1,
            outcome: Applied,
            failure: None,
            settled_by_next_run: False,
          )
        let _id = postgres(config).start_run(new_up_run(), connection)
        let _first = postgres(config).finish_run(end, connection)

        // Act
        let second = postgres(config).finish_run(end, connection)

        // Assert
        second
        |> should
        |> be_error()
        |> extract_sql_state()
        |> be_equal(Some("P0001"))
        |> or_fail_with("Expected the trigger to refuse a second close")
      }),
    ]),
  ])
}
