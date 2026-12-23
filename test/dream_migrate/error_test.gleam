//// Tests for what an error of Dream Migrate tells: its kind, its message,
//// its file and its line.

import dream_migrate/database.{
  AppliedMigration, ConfigInvalid, ConnectFailed, HistoryRow, LockTimedOut,
}
import dream_migrate/error.{
  Connecting, DatabaseFailure, InTransaction, NoTransaction, ReadingApplied,
  ReadingHistory, StartingPool, TakingLock, UpgradingTables, WritingHistory,
}
import dream_migrate/migration.{apply_migrations}
import dream_migrate/report.{Failed, SharedTimestamp}
import dream_migrate/settings.{folder, settings}
import dream_test/matchers.{
  be_equal, be_error, be_none, be_some, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/failed_migration.{
  connection_refused, failed_migration, failed_migration_without_sql_state,
  not_recorded_migration,
}
import fixtures/failures.{
  run_conflict, run_connection_failure, run_database_failure,
  run_failed_migration,
}
import fixtures/journal.{record_runs}
import fixtures/observed_sql.{read_folder_runs}
import fixtures/plan_inputs.{
  Folder, add_widget_color, applied_row, create_widgets, day_one, day_two,
  history_row,
}
import fixtures/sql_files.{write_files}
import fixtures/unreadable_folder.{unreadable_folder}
import gleam/option.{None, Some}
import matchers/extract_database_failure.{extract_database_failure}
import matchers/extract_kind_name.{extract_kind_name}
import matchers/extract_line_number.{extract_line_number}
import matchers/extract_message.{extract_message}
import matchers/extract_migration_path.{extract_migration_path}
import matchers/extract_split_hint.{extract_split_hint}

pub fn tests() -> TestSuite {
  describe("errors", [
    group("where the fault is", [
      it("names the line of a broken migration file", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_line_number()
        |> be_some()
        |> be_equal(3)
        |> or_fail_with("Expected line 3")
      }),
      it("names the file of a broken migration", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_migration_path()
        |> be_some()
        |> be_equal(
          "test/fixtures/folders/broken_file/20260101000000-create_notes.sql",
        )
        |> or_fail_with("Expected the path of the broken file")
      }),
      it("names no line for a migration without a down section", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing_down"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_line_number()
        |> be_none()
        |> or_fail_with("Expected no line")
      }),
      it("names no line for a fault that is not inside a file", fn() {
        // Arrange
        let path = "test/fixtures/folders/same_timestamp"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_line_number()
        |> be_none()
        |> or_fail_with("Expected no line")
      }),
    ]),
    group("the kind of a fault", [
      it("calls a migration file that breaks a rule invalid", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("invalid")
        |> or_fail_with("Expected an invalid error")
      }),
      it("calls a folder that cannot be read a failure", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
      it("calls a file that cannot be read a failure", fn() {
        // Arrange
        let path = unreadable_folder()

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
    ]),
    group("a migration that the database refused", [
      it("calls a migration that the database refused a failure", fn() {
        // Arrange
        let error = failed_migration(InTransaction, "23505")

        // Act
        let dream_error = run_failed_migration(error)

        // Assert
        dream_error
        |> should
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
      it("gives what the database said", fn() {
        // Act
        let error =
          run_failed_migration(failed_migration(InTransaction, "23505"))

        // Assert
        error
        |> should
        |> extract_database_failure()
        |> be_some()
        |> be_equal(DatabaseFailure(
          sql_state: Some("23505"),
          message: "CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
          detail: None,
          hint: None,
          position: None,
          described: "ERROR 23505: CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
        ))
        |> or_fail_with("Expected the database failure")
      }),
      it("gives no database failure for a broken file", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_database_failure()
        |> be_none()
        |> or_fail_with("Expected no database failure")
      }),
      it(
        "tells to split a file outside a transaction that holds more than one statement",
        fn() {
          // Act
          let error =
            run_failed_migration(failed_migration(NoTransaction, "25001"))

          // Assert
          error
          |> should
          |> extract_split_hint()
          |> be_some()
          |> be_equal(
            "This file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
          )
          |> or_fail_with("Expected the split hint")
        },
      ),
      it(
        "gives no split hint when the same failure happens inside a transaction",
        fn() {
          // Act
          let error =
            run_failed_migration(failed_migration(InTransaction, "25001"))

          // Assert
          error
          |> should
          |> extract_split_hint()
          |> be_none()
          |> or_fail_with("Expected no split hint")
        },
      ),
      it(
        "gives no split hint for another failure of a file outside a transaction",
        fn() {
          // Act
          let error =
            run_failed_migration(failed_migration(NoTransaction, "23505"))

          // Assert
          error
          |> should
          |> extract_split_hint()
          |> be_none()
          |> or_fail_with("Expected no split hint")
        },
      ),
      it("gives no split hint when the database sent no SQLSTATE", fn() {
        // Act
        let error = run_failed_migration(failed_migration_without_sql_state())

        // Assert
        error
        |> should
        |> extract_split_hint()
        |> be_none()
        |> or_fail_with("Expected no split hint")
      }),
      it("gives no split hint for a broken file", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_split_hint()
        |> be_none()
        |> or_fail_with("Expected no split hint")
      }),
      it("names no line for a migration that the database refused", fn() {
        // Act
        let error =
          run_failed_migration(failed_migration(NoTransaction, "25001"))

        // Assert
        error
        |> should
        |> extract_line_number()
        |> be_none()
        |> or_fail_with("Expected no line")
      }),
    ]),
    group("a run that the history or the database stops", [
      it("calls applied migrations that share a timestamp a conflict", fn() {
        // Arrange
        let rows = [
          SharedTimestamp(created_at: day_one(), names: [
            "create_widgets", "add_widget_color",
          ]),
        ]

        // Act
        let error = run_conflict(rows)

        // Assert
        error
        |> should
        |> extract_kind_name()
        |> be_equal("conflict")
        |> or_fail_with("Expected a conflict")
      }),
      it(
        "lists every pair of applied migrations that share a timestamp, and says nothing was changed",
        fn() {
          // Arrange
          let rows = [
            SharedTimestamp(created_at: day_one(), names: [
              "create_widgets", "add_widget_color",
            ]),
            SharedTimestamp(created_at: day_two(), names: [
              "add_widget_price", "add_widget_size",
            ]),
          ]

          // Act
          let error = run_conflict(rows)

          // Assert
          error
          |> should
          |> extract_message()
          |> be_equal(
            "these applied migrations share a timestamp, so nothing was changed: 2026-01-01T09:00:00Z create_widgets and add_widget_color; 2026-01-02T09:00:00Z add_widget_price and add_widget_size. Give each applied migration its own timestamp in _migrations",
          )
          |> or_fail_with("Expected both pairs in the message")
        },
      ),
      it(
        "gives no database failure for applied migrations that share a timestamp",
        fn() {
          // Arrange
          let rows = [
            SharedTimestamp(created_at: day_one(), names: [
              "create_widgets", "add_widget_color",
            ]),
          ]

          // Act
          let error = run_conflict(rows)

          // Assert
          error
          |> should
          |> extract_database_failure()
          |> be_none()
          |> or_fail_with("Expected no database failure")
        },
      ),
      it("calls a missing file of an applied migration a conflict", fn() {
        // Arrange
        let applied = [applied_row(create_widgets())]

        let options =
          write_files(
            Folder(migrations: [add_widget_color()], repeatables: []),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs(applied, []).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("conflict")
        |> or_fail_with("Expected a conflict")
      }),
      it("says where the missing file of an applied migration belongs", fn() {
        // Arrange
        let applied = [applied_row(create_widgets())]

        let options =
          write_files(
            Folder(migrations: [add_widget_color()], repeatables: []),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs(applied, []).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          options.folder
          <> "/20260101090000-create_widgets.sql: 20260101090000-create_widgets was applied, but its file is missing from "
          <> options.folder
          <> ". Restore it from git",
        )
        |> or_fail_with("Expected the missing file message")
      }),
      it("calls a run blocked by a failed migration a conflict", fn() {
        // Arrange
        let history = [
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
        ]

        let options =
          write_files(
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            ),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs([], history).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("conflict")
        |> or_fail_with("Expected a conflict")
      }),
      it("says which failed migration blocks the run, and what to do", fn() {
        // Arrange
        let history = [
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
        ]

        let options =
          write_files(
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            ),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs([], history).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "blocked by a failed migration: 20260102090000-add_widget_color (history row 2) ran outside a transaction and may be half applied. Fix the database, then repair the migration",
        )
        |> or_fail_with("Expected the blocked message")
      }),
      it("names no file for a run blocked by a failed migration", fn() {
        // Arrange
        let history = [
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
        ]

        let options =
          write_files(
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            ),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs([], history).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_migration_path()
        |> be_none()
        |> or_fail_with("Expected no path")
      }),
      it("calls a changed file a conflict", fn() {
        // Arrange
        let applied = [
          AppliedMigration(
            ..applied_row(create_widgets()),
            sha256: "9999999999999999999999999999999999999999999999999999999999999999",
          ),
        ]

        let options =
          write_files(
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            ),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs(applied, []).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("conflict")
        |> or_fail_with("Expected a conflict")
      }),
      it("shows both hashes of a changed file", fn() {
        // Arrange
        let applied = [
          AppliedMigration(
            ..applied_row(create_widgets()),
            sha256: "9999999999999999999999999999999999999999999999999999999999999999",
          ),
        ]

        let options =
          write_files(
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            ),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs(applied, []).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          options.folder
          <> "/20260101090000-create_widgets.sql: changed after it was applied (applied sha256 9999999999999999999999999999999999999999999999999999999999999999, file now 261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35). Restore the file from git, or revert the migration with changed files accepted",
        )
        |> or_fail_with("Expected the changed file message")
      }),
      it("calls a migration out of order invalid", fn() {
        // Arrange
        let applied = [applied_row(add_widget_color())]

        let options =
          write_files(
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            ),
            settings(),
          )
        // Act
        let up_plan =
          apply_migrations(record_runs(applied, []).database, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("invalid")
        |> or_fail_with("Expected an invalid error")
      }),
      it(
        "names the newest applied migration for a migration out of order",
        fn() {
          // Arrange
          let applied = [applied_row(add_widget_color())]

          let options =
            write_files(
              Folder(
                migrations: [create_widgets(), add_widget_color()],
                repeatables: [],
              ),
              settings(),
            )
          // Act
          let up_plan =
            apply_migrations(record_runs(applied, []).database, options)

          // Assert
          up_plan
          |> should
          |> be_error()
          |> extract_message()
          |> be_equal(
            options.folder
            <> "/20260101090000-create_widgets.sql: is older than the newest applied migration, 20260102090000-add_widget_color. Give it a new timestamp, or allow out of order",
          )
          |> or_fail_with("Expected the out of order message")
        },
      ),
      it("calls SQL that was applied but not recorded a failure", fn() {
        // Arrange
        let error = not_recorded_migration()

        // Act
        let dream_error = run_failed_migration(error)

        // Assert
        dream_error
        |> should
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
      it(
        "says to check the database when SQL was applied but not recorded",
        fn() {
          // Arrange
          let error = not_recorded_migration()

          // Act
          let dream_error = run_failed_migration(error)

          // Assert
          dream_error
          |> should
          |> extract_message()
          |> be_equal(
            "test/fixtures/failures/outside/20260103090000-index_widget_color.sql: the SQL was applied, but it was not recorded: connection refused. Check the database before you repair this migration",
          )
          |> or_fail_with("Expected the not recorded message")
        },
      ),
      it("gives what the database said when SQL was not recorded", fn() {
        // Arrange
        let error = not_recorded_migration()

        // Act
        let dream_error = run_failed_migration(error)

        // Assert
        dream_error
        |> should
        |> extract_database_failure()
        |> be_some()
        |> be_equal(connection_refused())
        |> or_fail_with("Expected the database failure")
      }),
      it("calls a refused connection unavailable", fn() {
        // Arrange
        let failure = ConnectFailed(connection_refused())

        // Act
        let error = run_connection_failure(failure)

        // Assert
        error
        |> should
        |> extract_kind_name()
        |> be_equal("unavailable")
        |> or_fail_with("Expected an unavailable error")
      }),
      it("calls a config that is not valid invalid", fn() {
        // Arrange
        let failure = ConfigInvalid(connection_refused())

        // Act
        let error = run_connection_failure(failure)

        // Assert
        error
        |> should
        |> extract_kind_name()
        |> be_equal("invalid")
        |> or_fail_with("Expected an invalid error")
      }),
      it("says that the database pool could not start", fn() {
        // Arrange
        let step = StartingPool

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_message()
        |> be_equal("could not start the database pool: connection refused")
        |> or_fail_with("Expected: could not start the database pool")
      }),
      it("calls a lock that timed out a timeout", fn() {
        // Arrange
        let failure = LockTimedOut(connection_refused())

        // Act
        let error = run_connection_failure(failure)

        // Assert
        error
        |> should
        |> extract_kind_name()
        |> be_equal("timeout")
        |> or_fail_with("Expected a timeout error")
      }),
      it("gives what the database said when it refused a step", fn() {
        // Arrange
        let failure = ConnectFailed(connection_refused())

        // Act
        let error = run_connection_failure(failure)

        // Assert
        error
        |> should
        |> extract_database_failure()
        |> be_some()
        |> be_equal(connection_refused())
        |> or_fail_with("Expected the database failure")
      }),
      it("names no file for a step of the run", fn() {
        // Arrange
        let failure = ConnectFailed(connection_refused())

        // Act
        let error = run_connection_failure(failure)

        // Assert
        error
        |> should
        |> extract_migration_path()
        |> be_none()
        |> or_fail_with("Expected no path")
      }),
      it("calls a failed history write a failure", fn() {
        // Arrange
        let step = WritingHistory

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
      it("says that it could not connect", fn() {
        // Arrange
        let step = Connecting

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_message()
        |> be_equal("could not connect to the database: connection refused")
        |> or_fail_with("Expected: could not connect to the database")
      }),
      it("says that another run may hold the lock", fn() {
        // Arrange
        let step = TakingLock

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_message()
        |> be_equal(
          "could not take the migration lock in time, so another run may be applying migrations: connection refused",
        )
        |> or_fail_with(
          "Expected: could not take the migration lock in time, so another run may be applying migrations",
        )
      }),
      it("says that it could not upgrade its tables", fn() {
        // Arrange
        let step = UpgradingTables

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_message()
        |> be_equal(
          "could not upgrade the tables of Dream Migrate: connection refused",
        )
        |> or_fail_with(
          "Expected: could not upgrade the tables of Dream Migrate",
        )
      }),
      it("says that it could not read the applied migrations", fn() {
        // Arrange
        let step = ReadingApplied

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_message()
        |> be_equal("could not read the applied migrations: connection refused")
        |> or_fail_with("Expected: could not read the applied migrations")
      }),
      it("says that it could not read the history", fn() {
        // Arrange
        let step = ReadingHistory

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_message()
        |> be_equal("could not read the migration history: connection refused")
        |> or_fail_with("Expected: could not read the migration history")
      }),
      it("says that it could not write the history", fn() {
        // Arrange
        let step = WritingHistory

        // Act
        let error = run_database_failure(step, connection_refused())

        // Assert
        error
        |> should
        |> extract_message()
        |> be_equal("could not write the migration history: connection refused")
        |> or_fail_with("Expected: could not write the migration history")
      }),
    ]),
    group("what the message says", [
      it("says that SQL comes before the up line", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_without_up_marker"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_without_up_marker/20260101000000-create_notes.sql:1: the file needs the line --- migration:up before its SQL",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_without_up_marker/20260101000000-create_notes.sql:1: the file needs the line --- migration:up before its SQL",
        )
      }),
      it("names a marker that it does not know", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_unknown_marker"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_unknown_marker/20260101000000-create_notes.sql:3: --- migration:dwon is not a marker that Dream Migrate knows",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_unknown_marker/20260101000000-create_notes.sql:3: --- migration:dwon is not a marker that Dream Migrate knows",
        )
      }),
      it("names a marker that is out of place", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/broken_file/20260101000000-create_notes.sql:3: --- migration:up is out of place",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/broken_file/20260101000000-create_notes.sql:3: --- migration:up is out of place",
        )
      }),
      it("says that the up section has no SQL", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_empty_up"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_empty_up/20260101000000-create_notes.sql:1: the up section has no SQL",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_empty_up/20260101000000-create_notes.sql:1: the up section has no SQL",
        )
      }),
      it("says that the down section has no SQL", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_empty_down"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_empty_down/20260101000000-create_notes.sql:3: the down section has no SQL",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_empty_down/20260101000000-create_notes.sql:3: the down section has no SQL",
        )
      }),
      it("says that the file ends before its end line", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_without_end_marker"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_without_end_marker/20260101000000-create_notes.sql:4: the file ends before its --- migration:end line",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_without_end_marker/20260101000000-create_notes.sql:4: the file ends before its --- migration:end line",
        )
      }),
      it("says that only blank lines may follow the end line", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_text_after_end"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_text_after_end/20260101000000-create_notes.sql:6: only blank lines may follow --- migration:end",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_text_after_end/20260101000000-create_notes.sql:6: only blank lines may follow --- migration:end",
        )
      }),
      it("says why a folder cannot be read", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/missing: the folder cannot be read (enoent)",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/missing: the folder cannot be read (enoent)",
        )
      }),
      it("says why a file cannot be read", fn() {
        // Arrange
        let path = unreadable_folder()

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "build/fixtures/unreadable/20260101000000-create_notes.sql: the file cannot be read (eacces)",
        )
        |> or_fail_with(
          "Expected the message: build/fixtures/unreadable/20260101000000-create_notes.sql: the file cannot be read (eacces)",
        )
      }),
      it("says that a file is not text", fn() {
        // Arrange
        let path = "test/fixtures/folders/not_text"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/not_text/20260101000000-create_notes.sql: the file is not UTF-8 text",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/not_text/20260101000000-create_notes.sql: the file is not UTF-8 text",
        )
      }),
      it("shows how a migration file is named", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_with_capitals"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/name_with_capitals/20260101000000-Create_Notes.sql: a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/name_with_capitals/20260101000000-Create_Notes.sql: a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql",
        )
      }),
      it("shows how a repeatable file is named", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_bad_name"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_with_bad_name/repeatable/widget_kinds.sql: a repeatable file is named {number}_{name}.sql, for example 1_widget_kinds.sql",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/repeatable_with_bad_name/repeatable/widget_kinds.sql: a repeatable file is named {number}_{name}.sql, for example 1_widget_kinds.sql",
        )
      }),
      it("says what a migration folder may hold", fn() {
        // Arrange
        let path = "test/fixtures/folders/unexpected_folder"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/unexpected_folder/archive: a migration folder holds only migration files and the folder repeatable, which holds only files",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/unexpected_folder/archive: a migration folder holds only migration files and the folder repeatable, which holds only files",
        )
      }),
      it("names both files with one timestamp", fn() {
        // Arrange
        let path = "test/fixtures/folders/same_timestamp"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/same_timestamp/20260101000000-create_users.sql: has the same timestamp as test/fixtures/folders/same_timestamp/20260101000000-create_notes.sql, so give one of them a new timestamp",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/same_timestamp/20260101000000-create_users.sql: has the same timestamp as test/fixtures/folders/same_timestamp/20260101000000-create_notes.sql, so give one of them a new timestamp",
        )
      }),
      it("names both repeatable files with one number", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_same_number"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_with_same_number/repeatable/1_widget_sizes.sql: has the same number as test/fixtures/folders/repeatable_with_same_number/repeatable/1_widget_kinds.sql, so give one of them a new number",
        )
        |> or_fail_with("Expected both files with the number 1")
      }),
      it("says what the database said about a failed migration", fn() {
        // Arrange
        let error = failed_migration(NoTransaction, "25001")

        // Act
        let dream_error = run_failed_migration(error)

        // Assert
        dream_error
        |> should
        |> extract_message()
        |> be_equal(
          "test/fixtures/failures/outside/20260103090000-index_widget_color.sql: the database refused the migration: ERROR 25001: CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
        )
        |> or_fail_with("Expected the database's own description")
      }),
      it("says that a migration has no down section", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing_down"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/missing_down/20260101000000-create_notes.sql: the file has no --- migration:down section",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/missing_down/20260101000000-create_notes.sql: the file has no --- migration:down section",
        )
      }),
      it("says that a repeatable file is never reverted", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_down"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_with_down/repeatable/1_widget_kinds.sql: a repeatable file has no --- migration:down section, because it is never reverted",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/repeatable_with_down/repeatable/1_widget_kinds.sql: a repeatable file has no --- migration:down section, because it is never reverted",
        )
      }),
      it("says that a repeatable file runs in a transaction", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_without_transaction"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_without_transaction/repeatable/1_widget_kinds.sql: a repeatable file always runs in a transaction, so its up line is --- migration:up",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/repeatable_without_transaction/repeatable/1_widget_kinds.sql: a repeatable file always runs in a transaction, so its up line is --- migration:up",
        )
      }),
    ]),
  ])
}
