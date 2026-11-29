//// Tests for the code of the docs: each file of `test/snippets` that the
//// README, the guides and the doc comments show.

import dream_errors.{Failed, Invalid, NotFound}
import dream_migrate/error.{
  BadMigrationName, FileFault, FolderFault, InTransaction, MarkerOutOfPlace,
  MigrateError, NoTransaction,
}
import dream_migrate/settings.{Settings, settings}
import dream_test/matchers.{
  be_equal, be_error, be_none, be_some, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import dream_test/vm.{Halted, VmOutcome}
import fixtures/command_line.{run_app_main_in_new_beam}
import fixtures/failed_migration.{failed_migration}
import fixtures/session_probe.{empty_run}
import gleam/option.{None, Some}
import gleam/result.{try}
import matchers/be_connect_failed.{be_connect_failed}
import matchers/extract_sql_state.{extract_sql_state}
import snippets/app_database.{app_database}
import snippets/app_settings.{app_settings}
import snippets/client_deadline_settings.{client_deadline_settings}
import snippets/command_settings.{command_settings}
import snippets/emergency_settings.{
  forward_only_settings, hotfix_settings, revert_settings,
}
import snippets/failed_sql_state.{failed_sql_state}
import snippets/failure_text.{failure_text}
import snippets/fault_location.{fault_location}
import snippets/production_settings.{production_settings}

pub fn tests() -> TestSuite {
  describe("the code of the docs", [
    group("finding where a migration needs a fix", [
      it("gives the file and the line of a broken file", fn() {
        // Arrange
        let error =
          Invalid(
            "priv/migrations/20260101000000-add_notes.sql:3: --- migration:up is out of place",
            MigrateError(
              path: Some("priv/migrations/20260101000000-add_notes.sql"),
              reason: FileFault(MarkerOutOfPlace(
                line: 3,
                marker: "--- migration:up",
              )),
            ),
          )

        // Act
        let location = fault_location(error)

        // Assert
        location
        |> should
        |> be_equal("priv/migrations/20260101000000-add_notes.sql line 3")
        |> or_fail_with("Expected the file and line 3")
      }),
      it("gives the file of a fault that has no line", fn() {
        // Arrange
        let error =
          Invalid(
            "priv/migrations/add_notes.sql: a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql",
            MigrateError(
              path: Some("priv/migrations/add_notes.sql"),
              reason: FolderFault(BadMigrationName),
            ),
          )

        // Act
        let location = fault_location(error)

        // Assert
        location
        |> should
        |> be_equal("priv/migrations/add_notes.sql")
        |> or_fail_with("Expected the file only")
      }),
      it("says so when an error has no migration file", fn() {
        // Arrange
        let error = NotFound("no migration named add_notes")

        // Act
        let location = fault_location(error)

        // Assert
        location
        |> should
        |> be_equal("no migration file")
        |> or_fail_with("Expected no migration file")
      }),
    ]),
    group("reading the SQLSTATE of a failed migration", [
      it("gives the SQLSTATE that the database sent", fn() {
        // Arrange
        let error = Failed("refused", failed_migration(InTransaction, "23505"))

        // Act
        let sql_state = failed_sql_state(error)

        // Assert
        sql_state
        |> should
        |> be_some()
        |> be_equal("23505")
        |> or_fail_with("Expected the SQLSTATE 23505")
      }),
      it("gives no SQLSTATE for an error that the database did not send", fn() {
        // Arrange
        let error = NotFound("no migration named add_notes")

        // Act
        let sql_state = failed_sql_state(error)

        // Assert
        sql_state
        |> should
        |> be_none()
        |> or_fail_with("Expected no SQLSTATE")
      }),
    ]),
    group("showing the split hint with the message", [
      it("adds the split hint after the message", fn() {
        // Arrange
        let error = Failed("refused", failed_migration(NoTransaction, "25001"))

        // Act
        let text = failure_text(error)

        // Assert
        text
        |> should
        |> be_equal(
          "refused\nThis file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
        )
        |> or_fail_with("Expected the message and the split hint")
      }),
      it("shows only the message when there is no hint", fn() {
        // Arrange
        let error = Failed("refused", failed_migration(InTransaction, "23505"))

        // Act
        let text = failure_text(error)

        // Assert
        text
        |> should
        |> be_equal("refused")
        |> or_fail_with("Expected the message only")
      }),
    ]),
    group("choosing settings", [
      it("shows the command of the app in the hints", fn() {
        // Act
        let chosen = command_settings()

        // Assert
        chosen
        |> should
        |> be_equal(
          Settings(..settings(), command: Some("gleam run -m proxy/migrate --")),
        )
        |> or_fail_with("Expected the command of proxy")
      }),
      it("keeps the folder and the timeouts of an app", fn() {
        // Act
        let chosen = app_settings()

        // Assert
        chosen
        |> should
        |> be_equal(Settings(
          folder: "db/migrations",
          lock_timeout_milliseconds: 10_000,
          statement_timeout_milliseconds: 900_000,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected the settings of app_settings")
      }),
      it("locks down a production database", fn() {
        // Act
        let chosen = production_settings()

        // Assert
        chosen
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: True,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected the settings of production_settings")
      }),
      it("lets a hotfix run out of order", fn() {
        // Act
        let chosen = hotfix_settings()

        // Assert
        chosen
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: True,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected the settings of hotfix_settings")
      }),
      it("reverts a changed migration on a locked database", fn() {
        // Act
        let chosen = revert_settings()

        // Assert
        chosen
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: True,
          allow_locked_down: True,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected the settings of revert_settings")
      }),
      it("reads migrations without a down section", fn() {
        // Act
        let chosen = forward_only_settings()

        // Assert
        chosen
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: True,
          command: None,
        ))
        |> or_fail_with("Expected the settings of forward_only_settings")
      }),
    ]),
    group("a client deadline", [
      it("gives up on a query after 20 minutes", fn() {
        // Act
        let chosen = client_deadline_settings()

        // Assert
        chosen
        |> should
        |> be_equal(
          Settings(..settings(), query_timeout_milliseconds: Some(1_200_000)),
        )
        |> or_fail_with("Expected a query timeout of 20 minutes")
      }),
    ]),
    group("the database of an app", [
      it("connects to the host of its config", fn() {
        // Arrange
        let database = app_database("secret")

        // Act
        let run = database.with_locked_connection(settings(), empty_run)

        // Assert
        run
        |> should
        |> be_error()
        |> be_connect_failed()
        |> extract_sql_state()
        |> be_none()
        |> or_fail_with("Expected no connection to db.internal")
      }),
    ]),
    group("the main of an app", [
      it("prints an error to stderr and exits 1 when no command is given", fn() {
        // Act
        use outcome <- try(run_app_main_in_new_beam([]))

        // Assert
        outcome
        |> should
        |> be_equal(VmOutcome(
          ending: Halted,
          exit_code: 1,
          stdout: "",
          stderr: "error: no command given\nhint: commands: migrate, status, validate, down, unlock-down, repair, create\n",
        ))
        |> or_fail_with("Expected the error on stderr and exit code 1")
      }),
    ]),
  ])
}
