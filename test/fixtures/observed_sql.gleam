//// Observe the actual SQL, bookkeeping and transaction the adapter receives.
//// Ask the public revert operation for the matching down section.

import dream_errors.{type Error, get_cause}
import dream_migrate/database.{
  type NewRun, type Step, AppliedMigration, InsertApplied, NoBookkeeping,
}
import dream_migrate/error.{
  type FileReason, type MigrateError, type Transaction, FileFault, InTransaction,
  MigrateError, MissingDownSection,
}
import dream_migrate/migration.{apply_migrations, run_revert}
import dream_migrate/settings.{type Settings, set_missing_down_allowed, settings}
import fixtures/journal.{read_events, record_runs}
import fixtures/plan_inputs.{
  type Folder, type Migration, type Repeatable, Folder, Migration, Repeatable,
  day_three,
}
import fixtures/sql_files.{write_files, write_sql_file}
import gleam/int.{parse}
import gleam/list.{filter_map, zip}
import gleam/option.{type Option, None, Some}
import gleam/result.{try}
import gleam/string.{split_once}

pub type MigrationFile {
  MigrationFile(up: String, down: Option(String), transaction: Transaction)
}

pub fn read_folder_runs(
  options: Settings,
) -> Result(Folder, Error(MigrateError)) {
  let journal = record_runs([], [])
  use _ <- try(apply_migrations(journal.database, options))
  let runs = zip(read_events(journal.starts), read_events(journal.statements))
  Ok(Folder(
    filter_map(runs, read_migration(options, _)),
    filter_map(runs, read_repeatable(options, _)),
  ))
}

pub fn read_file_steps(text: String) -> Result(MigrationFile, FileReason) {
  let options =
    write_files(Folder([], []), settings()) |> set_missing_down_allowed
  write_sql_file(options.folder <> "/20260101090000-observe_file.sql", text)
  case read_folder_runs(options) {
    Ok(folder) -> {
      let assert [only] = folder.migrations
      Ok(MigrationFile(only.up, only.down, only.transaction))
    }
    Error(error) -> {
      let assert MigrateError(_, FileFault(reason)) = get_cause(error)
      Error(reason)
    }
  }
}

fn read_migration(
  options: Settings,
  run: #(NewRun, #(Transaction, Step)),
) -> Result(Migration, Nil) {
  let #(start, #(transaction, step)) = run
  case step.bookkeeping {
    InsertApplied(name, sha256, created_at) -> {
      let assert Some(full) = start.migration
      let row = AppliedMigration(name, sha256, created_at, day_three())
      let journal = record_runs([row], [])
      let down =
        read_down(
          run_revert(journal.database, options),
          read_events(journal.statements),
          transaction,
        )
      Ok(Migration(
        options.folder <> "/" <> full <> ".sql",
        created_at,
        name,
        full,
        sha256,
        step.sql,
        down,
        transaction,
      ))
    }
    _ -> Error(Nil)
  }
}

fn read_down(
  outcome: Result(a, Error(MigrateError)),
  events: List(#(Transaction, Step)),
  transaction: Transaction,
) -> Option(String) {
  case outcome {
    Ok(_) -> {
      let assert [#(actual, step)] = events
      let assert True = actual == transaction
      Some(step.sql)
    }
    Error(error) -> {
      let assert MigrateError(_, FileFault(MissingDownSection)) =
        get_cause(error)
      let assert [] = events
      None
    }
  }
}

fn read_repeatable(
  options: Settings,
  run: #(NewRun, #(Transaction, Step)),
) -> Result(Repeatable, Nil) {
  let #(start, #(transaction, step)) = run
  case step.bookkeeping {
    NoBookkeeping -> {
      let assert InTransaction = transaction
      let assert Some("repeatable/" <> name) = start.migration
      let assert Some(sha256) = start.sha256
      let assert Ok(#(digits, _)) = split_once(name, "_")
      let assert Ok(number) = parse(digits)
      Ok(Repeatable(
        options.folder <> "/repeatable/" <> name <> ".sql",
        number,
        name,
        sha256,
        step.sql,
      ))
    }
    _ -> Error(Nil)
  }
}
