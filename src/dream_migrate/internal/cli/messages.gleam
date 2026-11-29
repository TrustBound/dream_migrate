//// The lines that the command line prints to stderr: for arguments that
//// are not a command, and for an error of the library, with a `hint:`
//// line for each error whose fix is a command.

import dream_errors.{type Error, cause, message}
import dream_migrate/error.{
  type MigrateError, BlockedByFailedRun, ChangedAfterApplied, DownLocked,
  FileFault, MigrateError, MissingDownSection, OutOfOrder, PlanFault, split_hint,
}
import dream_migrate/internal/cli/arguments.{
  type ArgumentError, type Command, CreateWithoutName, DownCommand, NoCommand,
  NotTaken, ReasonWithoutText, RepairWithoutName, UnknownCommand,
}
import gleam/list.{flatten, map}
import gleam/option.{type Option, None, Some}
import gleam/string.{join}

const commands_hint =
  "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create"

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

/// The error line of an error of the library, its message unchanged
/// after `error: `, then its hint lines. `command` is the command that
/// ran, and `prefix` is the command of the settings, if any.
pub fn error_lines(
  error: Error(MigrateError),
  ran: Command,
  prefix: Option(String),
) -> List(String) {
  flatten([
    ["error: " <> message(error)],
    map(hints_of(error, ran, prefix), hint_line),
    split_hint_lines(error),
  ])
}

/// The hint of the library for a file that runs outside a transaction and
/// holds more than one statement.
fn split_hint_lines(error: Error(MigrateError)) -> List(String) {
  case split_hint(error) {
    Some(hint) -> [hint_line(hint)]
    None -> []
  }
}

fn hint_line(hint: String) -> String {
  "hint: " <> hint
}

fn hints_of(
  error: Error(MigrateError),
  ran: Command,
  prefix: Option(String),
) -> List(String) {
  case cause(error), ran {
    Some(MigrateError(reason: PlanFault(DownLocked(..)), ..)), _ -> [
      "to revert anyway: " <> command_line(prefix, "down --allow-locked-down"),
      "to unlock: " <> command_line(prefix, "unlock-down --reason \"...\""),
    ]
    Some(MigrateError(
      path: Some(path),
      reason: PlanFault(ChangedAfterApplied(..)),
    )),
      _
    -> [
      "to restore it: git checkout -- " <> path,
      "to revert it: " <> command_line(prefix, "down --accept-changed-files"),
    ]
    Some(MigrateError(reason: PlanFault(OutOfOrder(..)), ..)), _ -> [
      "for a hotfix only: "
      <> command_line(prefix, "migrate --allow-out-of-order"),
    ]
    Some(MigrateError(reason: PlanFault(BlockedByFailedRun(migration:, ..)), ..)),
      _
    -> [command_line(prefix, "repair " <> migration <> " --reason \"...\"")]
    Some(MigrateError(reason: FileFault(MissingDownSection), ..)),
      DownCommand(..)
    -> []
    Some(MigrateError(reason: FileFault(MissingDownSection), ..)), _ -> [
      "write a down section, or set allow_missing_down if this app does not write them",
    ]
    _, _ -> []
  }
}
