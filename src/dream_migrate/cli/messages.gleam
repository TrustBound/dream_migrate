//// The lines that the command line prints to stderr for arguments that
//// are not a command.

import dream_migrate/cli/arguments.{
  type ArgumentError, CreateWithoutName, NoCommand, NotTaken, ReasonWithoutText,
  RepairWithoutName, UnknownCommand,
}
import gleam/option.{type Option, None, Some}
import gleam/string.{join}

const commands_hint =
  "hint: commands: migrate, status, validate, down, unlock-down, repair, create"

/// The error line and the hint lines of `error`. `command` is the command
/// that runs the migrations of the app, if the settings name one.
pub fn argument_error_lines(
  error: ArgumentError,
  command: Option(String),
) -> List(String) {
  case error {
    NoCommand -> ["error: no command given", commands_hint]
    UnknownCommand(command: word) -> [
      "error: " <> word <> " is not a command",
      commands_hint,
    ]
    NotTaken(command: taker, word:, takes:) -> [
      "error: " <> taker <> " does not take " <> word,
      takes_hint(taker, takes),
    ]
    RepairWithoutName -> [
      "error: repair needs the name of the failed migration",
      "hint: " <> command_line(command, "repair <migration> --reason \"...\""),
    ]
    CreateWithoutName -> [
      "error: create needs a name for the migration",
      "hint: " <> command_line(command, "create <name>"),
    ]
    ReasonWithoutText -> [
      "error: --reason needs a text, for example --reason \"staging copy of production\"",
    ]
  }
}

/// The words of a command as the app runs them: after the command of
/// the settings, or alone when the settings name none.
pub fn command_line(command: Option(String), words: String) -> String {
  case command {
    Some(prefix) -> prefix <> " " <> words
    None -> words
  }
}

fn takes_hint(command: String, takes: List(String)) -> String {
  case takes {
    [] -> "hint: " <> command <> " takes no flags"
    _ -> "hint: " <> command <> " takes: " <> join(takes, ", ")
  }
}
