//// Tests for what the command line prints for arguments that are not a
//// command.

import dream_migrate/error.{
  BlockedByFailedRun, ChangedAfterApplied, DownLocked, FileFault, MigrateError,
  MissingDownSection, NoTransaction, NotFailed, OutOfOrder, PlanFault,
}
import dream_migrate/internal/cli/arguments.{
  CreateWithoutName, DownCommand, MigrateCommand, NoCommand, NotTaken,
  ReasonWithoutText, RepairCommand, RepairWithoutName, UnknownCommand,
}
import dream_migrate/internal/cli/messages.{argument_error_lines, error_lines}
import dream_migrate/internal/error/messages.{migrate_error_to_error} as _
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/failed_migration.{failed_migration}
import fixtures/plan_inputs.{day_one}
import gleam/option.{None, Some}

const proxy_command = Some("gleam run -m proxy/migrate --")

pub fn tests() -> TestSuite {
  describe("the errors of the command line", [
    group("arguments that are not a command", [
      it("says that no command was given, and lists the commands", fn() {
        // Act
        let lines = argument_error_lines(NoCommand, proxy_command)

        // Assert
        lines
        |> should
        |> be_equal([
          "error: no command given",
          "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says a word is not a command, and lists the commands", fn() {
        // Act
        let lines =
          argument_error_lines(UnknownCommand(command: "frob"), proxy_command)

        // Assert
        lines
        |> should
        |> be_equal([
          "error: frob is not a command",
          "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says a command does not take a flag, and what it takes", fn() {
        // Act
        let lines =
          argument_error_lines(
            NotTaken(command: "status", word: "--lock-down", takes: ["--json"]),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: status does not take --lock-down",
          "hint: status takes: --json",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says when a command takes no flags", fn() {
        // Act
        let lines =
          argument_error_lines(
            NotTaken(command: "validate", word: "--json", takes: []),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: validate does not take --json",
          "hint: validate takes no flags",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("shows how to repair with the name of the migration", fn() {
        // Act
        let lines = argument_error_lines(RepairWithoutName, proxy_command)

        // Assert
        lines
        |> should
        |> be_equal([
          "error: repair needs the name of the failed migration",
          "hint: gleam run -m proxy/migrate -- repair <migration> --reason \"...\"",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("shows how to create with a name", fn() {
        // Act
        let lines = argument_error_lines(CreateWithoutName, proxy_command)

        // Assert
        lines
        |> should
        |> be_equal([
          "error: create needs a name for the migration",
          "hint: gleam run -m proxy/migrate -- create <name>",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says that --reason needs a text", fn() {
        // Act
        let lines = argument_error_lines(ReasonWithoutText, proxy_command)

        // Assert
        lines
        |> should
        |> be_equal([
          "error: --reason needs a text, for example --reason \"staging copy of production\"",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("shows only the command words when no command is set", fn() {
        // Act
        let lines = argument_error_lines(CreateWithoutName, None)

        // Assert
        lines
        |> should
        |> be_equal([
          "error: create needs a name for the migration",
          "hint: create <name>",
        ])
        |> or_fail_with("Expected the hint without a command")
      }),
    ]),
    group("an error of the library", [
      it("shows how to revert anyway or unlock when down is locked", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: None,
            reason: PlanFault(DownLocked(
              locked_by: "migrator",
              locked_at: day_one(),
              locked_reason: None,
            )),
          ))

        // Act
        let lines =
          error_lines(
            error,
            DownCommand(allow_locked_down: False, accept_changed_files: False),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: down is locked on this database (by migrator at 2026-01-01T09:00:00Z), so nothing was reverted. Allow locked down to revert anyway, or unlock down",
          "hint: to revert anyway: gleam run -m proxy/migrate -- down --allow-locked-down",
          "hint: to unlock: gleam run -m proxy/migrate -- unlock-down --reason \"...\"",
        ])
        |> or_fail_with("Expected the error and both hints")
      }),
      it("shows only the command words in a hint when no command is set", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: None,
            reason: PlanFault(DownLocked(
              locked_by: "migrator",
              locked_at: day_one(),
              locked_reason: None,
            )),
          ))

        // Act
        let lines =
          error_lines(
            error,
            DownCommand(allow_locked_down: False, accept_changed_files: False),
            None,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: down is locked on this database (by migrator at 2026-01-01T09:00:00Z), so nothing was reverted. Allow locked down to revert anyway, or unlock down",
          "hint: to revert anyway: down --allow-locked-down",
          "hint: to unlock: unlock-down --reason \"...\"",
        ])
        |> or_fail_with("Expected the hints without a command")
      }),
      it("shows how to restore or revert a changed file", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: Some(
              "priv/migrations/20260811234446-chat_message_thinking_content.sql",
            ),
            reason: PlanFault(ChangedAfterApplied(
              applied_sha256: "6f30bd57ea13dd0ff173faa9b4364f0b131a314d7ef4ff9f78eb2939f3bcd689",
              file_sha256: "b32846508ad958029e7e1b4ee1068427d001029c02647c165d20432de6abad8b",
            )),
          ))

        // Act
        let lines =
          error_lines(
            error,
            MigrateCommand(allow_out_of_order: False),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: priv/migrations/20260811234446-chat_message_thinking_content.sql: changed after it was applied (applied sha256 6f30bd57ea13dd0ff173faa9b4364f0b131a314d7ef4ff9f78eb2939f3bcd689, file now b32846508ad958029e7e1b4ee1068427d001029c02647c165d20432de6abad8b). Restore the file from git, or revert the migration with changed files accepted",
          "hint: to restore it: git checkout -- priv/migrations/20260811234446-chat_message_thinking_content.sql",
          "hint: to revert it: gleam run -m proxy/migrate -- down --accept-changed-files",
        ])
        |> or_fail_with("Expected the error and both hints")
      }),
      it("shows the hotfix flag for a migration out of order", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: Some("priv/migrations/20261130120000-add_notes.sql"),
            reason: PlanFault(OutOfOrder(
              newest_applied: "20261201090000-index_chat_messages_thread",
            )),
          ))

        // Act
        let lines =
          error_lines(
            error,
            MigrateCommand(allow_out_of_order: False),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: priv/migrations/20261130120000-add_notes.sql: is older than the newest applied migration, 20261201090000-index_chat_messages_thread. Give it a new timestamp, or allow out of order",
          "hint: for a hotfix only: gleam run -m proxy/migrate -- migrate --allow-out-of-order",
        ])
        |> or_fail_with("Expected the error and the hotfix hint")
      }),
      it("shows how to repair the failed migration by its name", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: None,
            reason: PlanFault(BlockedByFailedRun(
              history_id: 412,
              migration: "20261201090000-index_chat_messages_thread",
            )),
          ))

        // Act
        let lines =
          error_lines(
            error,
            MigrateCommand(allow_out_of_order: False),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: blocked by a failed migration: 20261201090000-index_chat_messages_thread (history row 412) ran outside a transaction and may be half applied. Fix the database, then repair the migration",
          "hint: gleam run -m proxy/migrate -- repair 20261201090000-index_chat_messages_thread --reason \"...\"",
        ])
        |> or_fail_with("Expected the error and the repair hint")
      }),
      it("says how to fix a file with no down section", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: Some(
              "priv/migrations/20261201090000-index_chat_messages_thread.sql",
            ),
            reason: FileFault(MissingDownSection),
          ))

        // Act
        let lines =
          error_lines(
            error,
            MigrateCommand(allow_out_of_order: False),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: priv/migrations/20261201090000-index_chat_messages_thread.sql: the file has no --- migration:down section",
          "hint: write a down section, or set allow_missing_down if this app does not write them",
        ])
        |> or_fail_with("Expected the error and the down section hint")
      }),
      it("gives no hint when down meets a file with no down section", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: Some(
              "priv/migrations/20261201090000-index_chat_messages_thread.sql",
            ),
            reason: FileFault(MissingDownSection),
          ))

        // Act
        let lines =
          error_lines(
            error,
            DownCommand(allow_locked_down: False, accept_changed_files: False),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: priv/migrations/20261201090000-index_chat_messages_thread.sql: the file has no --- migration:down section",
        ])
        |> or_fail_with("Expected the error only")
      }),
      it("adds the split hint of the library", fn() {
        // Arrange
        let error =
          migrate_error_to_error(failed_migration(NoTransaction, "25001"))

        // Act
        let lines =
          error_lines(
            error,
            MigrateCommand(allow_out_of_order: False),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: priv/migrations/20260103090000-index_widget_color.sql: the database refused the migration: ERROR 25001: CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
          "hint: This file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
        ])
        |> or_fail_with("Expected the error and the split hint")
      }),
      it("prints an error whose fix is not a command on one line", fn() {
        // Arrange
        let error =
          migrate_error_to_error(MigrateError(
            path: None,
            reason: PlanFault(NotFailed(
              migration: "20261201090000-index_chat_messages_thread",
            )),
          ))

        // Act
        let lines =
          error_lines(
            error,
            RepairCommand(
              migration: "20261201090000-index_chat_messages_thread",
              reason: None,
            ),
            proxy_command,
          )

        // Assert
        lines
        |> should
        |> be_equal([
          "error: 20261201090000-index_chat_messages_thread has no failed run to repair, so nothing was written",
        ])
        |> or_fail_with("Expected the error only")
      }),
    ]),
  ])
}
