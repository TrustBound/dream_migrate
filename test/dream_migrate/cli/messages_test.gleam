//// Tests for what the command line prints for arguments that are not a
//// command.

import dream_migrate/cli/arguments.{
  CreateWithoutName, NoCommand, NotTaken, ReasonWithoutText, RepairWithoutName,
  UnknownCommand,
}
import dream_migrate/cli/messages.{argument_error_lines}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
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
          "hint: commands: migrate, status, validate, down, unlock-down, repair, create",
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
          "hint: commands: migrate, status, validate, down, unlock-down, repair, create",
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
  ])
}
