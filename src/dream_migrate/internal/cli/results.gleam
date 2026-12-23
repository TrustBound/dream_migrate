//// Runs one command of the command line, then gives the lines that it
//// prints to stdout with its exit code. An error of the library is given
//// back as it is, for the error lines.

import dream_errors.{type Error}
import dream_migrate/database.{type Database}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/cli/arguments.{
  type Command, CreateCommand, DownCommand, LockDownCommand, MigrateCommand,
  RepairCommand, StatusCommand, UnlockDownCommand, ValidateCommand,
}
import dream_migrate/internal/cli/status_text.{
  format_attention_lines, format_counts_line, format_lock_change_line,
  format_status_lines,
}
import dream_migrate/internal/status/json.{status_to_json}
import dream_migrate/migration.{
  apply_migrations, create_migration, remove_down_lock, run_repair, run_revert,
  set_down_lock, validate_migrations,
}
import dream_migrate/report.{type Ran, type Validation}
import dream_migrate/settings.{
  type Settings, set_changed_files_accepted, set_locked_down_allowed,
  set_out_of_order_allowed,
}
import dream_migrate/status.{get_status}
import gleam/list.{drop, flatten, is_empty, map}
import gleam/option.{type Option, None, Some}
import gleam/result.{try}
import gleam/string.{starts_with}

/// The stdout lines of a command and its exit code.
pub type Printed {
  Printed(lines: List(String), exit_code: Int)
}

/// Runs `command` with the settings and its flags.
pub fn run_command(
  command: Command,
  settings: Settings,
  database: Database(connection),
) -> Result(Printed, Error(MigrateError)) {
  case command {
    MigrateCommand(allow_out_of_order: out_of_order) ->
      settings
      |> apply_flags(out_of_order, set_out_of_order_allowed)
      |> run_migrate(database)
    StatusCommand(json:) -> run_status(settings, database, json)
    ValidateCommand -> run_validate(settings, database)
    DownCommand(allow_locked_down: allowed, accept_changed_files: accepted) ->
      settings
      |> apply_flags(allowed, set_locked_down_allowed)
      |> apply_flags(accepted, set_changed_files_accepted)
      |> run_down(database)
    LockDownCommand(reason:) -> run_lock_down(settings, database, reason)
    UnlockDownCommand(reason:) -> run_unlock_down(settings, database, reason)
    RepairCommand(migration:, reason:) ->
      run_repair(database, settings, migration:, reason:)
      |> result.map(repaired(_, migration, reason))
    CreateCommand(name:) ->
      create_migration(settings, name:) |> result.map(created)
  }
}

fn apply_flags(
  settings: Settings,
  on: Bool,
  setter: fn(Settings) -> Settings,
) -> Settings {
  case on {
    True -> setter(settings)
    False -> settings
  }
}

fn printed(lines: List(String)) -> Printed {
  Printed(lines:, exit_code: 0)
}

fn run_migrate(
  settings: Settings,
  database: Database(connection),
) -> Result(Printed, Error(MigrateError)) {
  use report <- try(apply_migrations(database, settings))
  use status <- try(get_status(database, settings))
  Ok(
    printed(
      flatten([
        map(report.ran, format_ran_line),
        [format_after_run_line(report.ran, format_counts_line(status))],
      ]),
    ),
  )
}

/// `applied` for a migration, `ran` for a repeatable file.
fn format_ran_line(ran: Ran) -> String {
  case starts_with(ran.migration, "repeatable/") {
    True -> "ran " <> ran.migration
    False -> "applied " <> ran.migration
  }
}

fn format_after_run_line(ran: List(Ran), counts: String) -> String {
  case ran {
    [] -> "nothing to apply: " <> counts
    _ -> counts
  }
}

fn run_status(
  settings: Settings,
  database: Database(connection),
  json: Bool,
) -> Result(Printed, Error(MigrateError)) {
  use status <- try(get_status(database, settings))
  case json {
    True -> Ok(printed([status_to_json(status)]))
    False -> Ok(printed(format_status_lines(status)))
  }
}

/// With problems, the attention sections of the status, and exit code 1.
fn run_validate(
  settings: Settings,
  database: Database(connection),
) -> Result(Printed, Error(MigrateError)) {
  use validation <- try(validate_migrations(database, settings))
  use status <- try(get_status(database, settings))
  case has_problems(validation) {
    True ->
      Ok(Printed(
        lines: drop(
          format_attention_lines(status, validation.shared_timestamps),
          1,
        ),
        exit_code: 1,
      ))
    False -> Ok(printed(["valid: " <> format_counts_line(status)]))
  }
}

fn has_problems(validation: Validation) -> Bool {
  has_file_problems(validation) || has_order_problems(validation)
}

fn run_down(
  settings: Settings,
  database: Database(connection),
) -> Result(Printed, Error(MigrateError)) {
  use report <- try(run_revert(database, settings))
  case report.ran {
    [] -> Ok(printed(["nothing to revert"]))
    [_, ..] -> reverted(report.ran, settings, database)
  }
}

fn reverted(
  ran: List(Ran),
  settings: Settings,
  database: Database(connection),
) -> Result(Printed, Error(MigrateError)) {
  use status <- try(get_status(database, settings))
  Ok(
    printed(
      flatten([map(ran, format_reverted_line), [format_counts_line(status)]]),
    ),
  )
}

fn format_reverted_line(ran: Ran) -> String {
  "reverted " <> ran.migration
}

fn run_lock_down(
  settings: Settings,
  database: Database(connection),
  reason: Option(String),
) -> Result(Printed, Error(MigrateError)) {
  use report <- try(set_down_lock(database, settings, reason:))
  case report.down_lock {
    Some(change) -> Ok(printed([format_lock_change_line(change)]))
    None -> Ok(printed(["down: already locked, nothing was written"]))
  }
}

fn run_unlock_down(
  settings: Settings,
  database: Database(connection),
  reason: Option(String),
) -> Result(Printed, Error(MigrateError)) {
  use report <- try(remove_down_lock(database, settings, reason:))
  case report.down_lock {
    Some(change) -> Ok(printed([format_lock_change_line(change)]))
    None -> Ok(printed(["down: already unlocked, nothing was written"]))
  }
}

fn repaired(
  _nothing: Nil,
  migration: String,
  reason: Option(String),
) -> Printed {
  printed([
    "repaired " <> migration <> format_reason_text(reason),
    "the next migrate tries it again",
  ])
}

fn format_reason_text(reason: Option(String)) -> String {
  case reason {
    Some(reason) -> " (reason: " <> reason <> ")"
    None -> ""
  }
}

fn created(path: String) -> Printed {
  printed(["created " <> path])
}

fn has_file_problems(validation: Validation) -> Bool {
  !is_empty(validation.changed) || !is_empty(validation.missing)
}

fn has_order_problems(validation: Validation) -> Bool {
  !is_empty(validation.out_of_order) || !is_empty(validation.shared_timestamps)
}
