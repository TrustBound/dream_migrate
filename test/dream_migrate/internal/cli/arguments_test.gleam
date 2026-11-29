//// Tests for reading the arguments of the command line.

import dream_migrate/internal/cli/arguments.{
  CreateCommand, CreateWithoutName, DownCommand, LockDownCommand, MigrateCommand,
  NoCommand, NotTaken, ReasonWithoutText, RepairCommand, RepairWithoutName,
  StatusCommand, UnknownCommand, UnlockDownCommand, ValidateCommand,
  parse_arguments,
}
import dream_test/matchers.{be_equal, be_error, be_ok, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import gleam/option.{None, Some}

pub fn tests() -> TestSuite {
  describe("the arguments of the command line", [
    group("a command", [
      it("reads migrate", fn() {
        // Act
        let command = parse_arguments(["migrate"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(MigrateCommand(allow_out_of_order: False))
        |> or_fail_with("Expected the command")
      }),
      it("reads migrate with --allow-out-of-order", fn() {
        // Act
        let command = parse_arguments(["migrate", "--allow-out-of-order"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(MigrateCommand(allow_out_of_order: True))
        |> or_fail_with("Expected the command")
      }),
      it("reads status", fn() {
        // Act
        let command = parse_arguments(["status"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(StatusCommand(json: False))
        |> or_fail_with("Expected the command")
      }),
      it("reads status as JSON", fn() {
        // Act
        let command = parse_arguments(["status", "--json"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(StatusCommand(json: True))
        |> or_fail_with("Expected the command")
      }),
      it("reads validate", fn() {
        // Act
        let command = parse_arguments(["validate"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(ValidateCommand)
        |> or_fail_with("Expected the command")
      }),
      it("reads down", fn() {
        // Act
        let command = parse_arguments(["down"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(DownCommand(
          allow_locked_down: False,
          accept_changed_files: False,
        ))
        |> or_fail_with("Expected the command")
      }),
      it("reads down with its two flags", fn() {
        // Act
        let command =
          parse_arguments([
            "down",
            "--allow-locked-down",
            "--accept-changed-files",
          ])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(DownCommand(
          allow_locked_down: True,
          accept_changed_files: True,
        ))
        |> or_fail_with("Expected the command")
      }),
      it("reads lock-down without a reason", fn() {
        // Act
        let command = parse_arguments(["lock-down"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(LockDownCommand(reason: None))
        |> or_fail_with("Expected the command")
      }),
      it("reads lock-down with a reason", fn() {
        // Act
        let command = parse_arguments(["lock-down", "--reason", "production"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(LockDownCommand(reason: Some("production")))
        |> or_fail_with("Expected the command and its reason")
      }),
      it("reads unlock-down without a reason", fn() {
        // Act
        let command = parse_arguments(["unlock-down"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(UnlockDownCommand(reason: None))
        |> or_fail_with("Expected the command")
      }),
      it("reads unlock-down with a reason", fn() {
        // Act
        let command =
          parse_arguments([
            "unlock-down",
            "--reason",
            "staging copy of production",
          ])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(
          UnlockDownCommand(reason: Some("staging copy of production")),
        )
        |> or_fail_with("Expected the command")
      }),
      it("reads repair with the migration and a reason", fn() {
        // Act
        let command =
          parse_arguments([
            "repair",
            "20261201090000-index_chat_messages_thread",
            "--reason",
            "index built by hand",
          ])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(RepairCommand(
          migration: "20261201090000-index_chat_messages_thread",
          reason: Some("index built by hand"),
        ))
        |> or_fail_with("Expected the command")
      }),
      it("reads repair with the reason before the migration", fn() {
        // Act
        let command =
          parse_arguments([
            "repair",
            "--reason",
            "index built by hand",
            "20261201090000-index_chat_messages_thread",
          ])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(RepairCommand(
          migration: "20261201090000-index_chat_messages_thread",
          reason: Some("index built by hand"),
        ))
        |> or_fail_with("Expected the command")
      }),
      it("reads repair without a reason", fn() {
        // Act
        let command =
          parse_arguments([
            "repair",
            "20261201090000-index_chat_messages_thread",
          ])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(RepairCommand(
          migration: "20261201090000-index_chat_messages_thread",
          reason: None,
        ))
        |> or_fail_with("Expected the command")
      }),
      it("reads create with a name", fn() {
        // Act
        let command = parse_arguments(["create", "add_thread_index"])

        // Assert
        command
        |> should
        |> be_ok()
        |> be_equal(CreateCommand(name: "add_thread_index"))
        |> or_fail_with("Expected the command")
      }),
    ]),
    group("arguments that are not a command", [
      it("refuses no command", fn() {
        // Act
        let command = parse_arguments([])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(NoCommand)
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a word that is not a command", fn() {
        // Act
        let command = parse_arguments(["frob"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(UnknownCommand(command: "frob"))
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a flag that the command does not take", fn() {
        // Act
        let command = parse_arguments(["status", "--lock-down"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "status", word: "--lock-down", takes: ["--json"]),
        )
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a flag that down does not take", fn() {
        // Act
        let command = parse_arguments(["down", "--json"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "down", word: "--json", takes: [
            "--allow-locked-down",
            "--accept-changed-files",
          ]),
        )
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses the lock-down flag on migrate", fn() {
        // Act
        let command = parse_arguments(["migrate", "--lock-down"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "migrate", word: "--lock-down", takes: [
            "--allow-out-of-order",
          ]),
        )
        |> or_fail_with("Expected the lock-down flag to be refused")
      }),
      it("refuses a flag that lock-down does not take", fn() {
        // Act
        let command = parse_arguments(["lock-down", "--json"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "lock-down", word: "--json", takes: ["--reason"]),
        )
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a flag that unlock-down does not take", fn() {
        // Act
        let command = parse_arguments(["unlock-down", "--json"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "unlock-down", word: "--json", takes: ["--reason"]),
        )
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a flag that repair does not take", fn() {
        // Act
        let command =
          parse_arguments([
            "repair",
            "20261201090000-index_chat_messages_thread",
            "--lock-down",
          ])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "repair", word: "--lock-down", takes: ["--reason"]),
        )
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a flag on a command that takes none", fn() {
        // Act
        let command = parse_arguments(["validate", "--json"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(NotTaken(command: "validate", word: "--json", takes: []))
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a reason on a command that takes none", fn() {
        // Act
        let command = parse_arguments(["status", "--reason", "why"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "status", word: "--reason", takes: ["--json"]),
        )
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a name after a command that takes none", fn() {
        // Act
        let command = parse_arguments(["migrate", "now"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(
          NotTaken(command: "migrate", word: "now", takes: [
            "--allow-out-of-order",
          ]),
        )
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses a second name", fn() {
        // Act
        let command = parse_arguments(["create", "add_thread_index", "again"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(NotTaken(command: "create", word: "again", takes: []))
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses repair without the migration", fn() {
        // Act
        let command =
          parse_arguments(["repair", "--reason", "index built by hand"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(RepairWithoutName)
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses create without a name", fn() {
        // Act
        let command = parse_arguments(["create"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(CreateWithoutName)
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses --reason at the end", fn() {
        // Act
        let command = parse_arguments(["unlock-down", "--reason"])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(ReasonWithoutText)
        |> or_fail_with("Expected the arguments to be refused")
      }),
      it("refuses --reason followed by a flag", fn() {
        // Act
        let command =
          parse_arguments([
            "repair",
            "20261201090000-index_chat_messages_thread",
            "--reason",
            "--json",
          ])

        // Assert
        command
        |> should
        |> be_error()
        |> be_equal(ReasonWithoutText)
        |> or_fail_with("Expected the arguments to be refused")
      }),
    ]),
  ])
}
