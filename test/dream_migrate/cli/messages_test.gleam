//// Tests for what the command line prints for arguments that are not a
//// command.

import dream_migrate/database.{AppliedMigration}
import dream_migrate/error.{
  DatabaseFault, MigrateError, MigrationFailed, NoTransaction,
}
import dream_migrate/settings.{command, folder, settings}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/cli_rows.{failed_row, lock_row}
import fixtures/failed_migration.{failed_migration}
import fixtures/plan_inputs.{
  Folder, add_widget_color, applied_row, create_widgets,
  create_widgets_without_down,
}
import fixtures/sql_files.{write_files}
import fixtures/terminal.{Finished, InvalidPort, Refused, Snapshot, observe}

const proxy_command = "gleam run -m proxy/migrate --"

pub fn tests() -> TestSuite {
  describe("the errors of the command line", [
    group("arguments that are not a command", [
      it("says that no command was given, and lists the commands", fn() {
        // Arrange
        let options = settings() |> command(proxy_command)
        let target = InvalidPort
        // Act
        let result = observe([], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: no command given",
          "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says a word is not a command, and lists the commands", fn() {
        // Arrange
        let options = settings() |> command(proxy_command)
        let target = InvalidPort
        // Act
        let result = observe(["frob"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: frob is not a command",
          "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says a command does not take a flag, and what it takes", fn() {
        // Arrange
        let options = settings() |> command(proxy_command)
        let target = InvalidPort
        // Act
        let result = observe(["status", "--lock-down"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: status does not take --lock-down",
          "hint: status takes: --json",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says when a command takes no flags", fn() {
        // Arrange
        let options = settings() |> command(proxy_command)
        let target = InvalidPort
        // Act
        let result = observe(["validate", "--json"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: validate does not take --json",
          "hint: validate takes no flags",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("shows how to repair with the name of the migration", fn() {
        // Arrange
        let options = settings() |> command(proxy_command)
        let target = InvalidPort
        // Act
        let result = observe(["repair"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: repair needs the name of the failed migration",
          "hint: gleam run -m proxy/migrate -- repair <migration> --reason \"...\"",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("shows how to create with a name", fn() {
        // Arrange
        let options = settings() |> command(proxy_command)
        let target = InvalidPort
        // Act
        let result = observe(["create"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: create needs a name for the migration",
          "hint: gleam run -m proxy/migrate -- create <name>",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("says that --reason needs a text", fn() {
        // Arrange
        let options = settings() |> command(proxy_command)
        let target = InvalidPort
        // Act
        let result = observe(["unlock-down", "--reason"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: --reason needs a text, for example --reason \"staging copy of production\"",
        ])
        |> or_fail_with("Expected the lines of the page")
      }),
      it("shows only the command words when no command is set", fn() {
        // Arrange
        let options = settings()
        let target = InvalidPort
        // Act
        let result = observe(["create"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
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
        let options =
          write_files(Folder([], []), settings() |> command(proxy_command))
        let target = Snapshot([], [lock_row()])
        // Act
        let result = observe(["down"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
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
        let options = write_files(Folder([], []), settings())
        let target = Snapshot([], [lock_row()])
        // Act
        let result = observe(["down"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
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
        let options =
          write_files(
            Folder([create_widgets()], []),
            settings() |> command(proxy_command),
          )
        let target =
          Snapshot(
            [
              AppliedMigration(
                ..applied_row(create_widgets()),
                sha256: "6f30bd57ea13dd0ff173faa9b4364f0b131a314d7ef4ff9f78eb2939f3bcd689",
              ),
            ],
            [],
          )
        // Act
        let result = observe(["migrate"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: "
            <> options.folder
            <> "/20260101090000-create_widgets.sql: changed after it was applied (applied sha256 6f30bd57ea13dd0ff173faa9b4364f0b131a314d7ef4ff9f78eb2939f3bcd689, file now 261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35). Restore the file from git, or revert the migration with changed files accepted",
          "hint: to restore it: git checkout -- "
            <> options.folder
            <> "/20260101090000-create_widgets.sql",
          "hint: to revert it: gleam run -m proxy/migrate -- down --accept-changed-files",
        ])
        |> or_fail_with("Expected the error and both hints")
      }),
      it("shows the hotfix flag for a migration out of order", fn() {
        // Arrange
        let options =
          write_files(
            Folder([create_widgets(), add_widget_color()], []),
            settings() |> command(proxy_command),
          )
        let target = Snapshot([applied_row(add_widget_color())], [])
        // Act
        let result = observe(["migrate"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: "
            <> options.folder
            <> "/20260101090000-create_widgets.sql: is older than the newest applied migration, 20260102090000-add_widget_color. Give it a new timestamp, or allow out of order",
          "hint: for a hotfix only: gleam run -m proxy/migrate -- migrate --allow-out-of-order",
        ])
        |> or_fail_with("Expected the error and the hotfix hint")
      }),
      it("shows how to repair the failed migration by its name", fn() {
        // Arrange
        let options =
          write_files(Folder([], []), settings() |> command(proxy_command))
        let target =
          Snapshot([], [failed_row("20261201090000-index_chat_messages_thread")])
        // Act
        let result = observe(["migrate"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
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
        let options =
          write_files(
            Folder([create_widgets_without_down()], []),
            settings() |> command(proxy_command),
          )
        let target = Snapshot([], [])
        // Act
        let result = observe(["migrate"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: "
            <> options.folder
            <> "/20260101090000-create_widgets.sql: the file has no --- migration:down section",
          "hint: write a down section, or set allow_missing_down if this app does not write them",
        ])
        |> or_fail_with("Expected the error and the down section hint")
      }),
      it("gives no hint when down meets a file with no down section", fn() {
        // Arrange
        let options =
          write_files(
            Folder([create_widgets_without_down()], []),
            settings() |> command(proxy_command),
          )
        let target = Snapshot([], [])
        // Act
        let result = observe(["down"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: "
          <> options.folder
          <> "/20260101090000-create_widgets.sql: the file has no --- migration:down section",
        ])
        |> or_fail_with("Expected the error only")
      }),
      it("adds the split hint of the library", fn() {
        // Arrange
        let assert MigrateError(_, DatabaseFault(MigrationFailed(_, failure))) =
          failed_migration(NoTransaction, "25001")
        let options =
          settings()
          |> command(proxy_command)
          |> folder("test/fixtures/failures/outside")
        let target = Refused(failure)
        // Act
        let result = observe(["migrate"], options, target)
        // Assert
        let assert Finished([], lines, 1) = result
        lines
        |> should
        |> be_equal([
          "error: test/fixtures/failures/outside/20260103090000-index_widget_color.sql: the database refused the migration: ERROR 25001: CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
          "hint: This file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
        ])
        |> or_fail_with("Expected the error and the split hint")
      }),
      it("prints an error whose fix is not a command on one line", fn() {
        // Arrange
        let options =
          write_files(Folder([], []), settings() |> command(proxy_command))
        let target = Snapshot([], [])
        // Act
        let result =
          observe(
            ["repair", "20261201090000-index_chat_messages_thread"],
            options,
            target,
          )
        // Assert
        let assert Finished([], lines, 1) = result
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
