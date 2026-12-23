//// The check of a migration folder against the applied migrations. It
//// finds every problem at once, and changes nothing.

import dream_errors.{type Error}
import dream_migrate/database.{
  type AppliedMigration, type CheckedFacts, type CheckedFailure, type Database,
  AppliedReadFailed, HistoryReadFailed,
}
import dream_migrate/error.{type MigrateError, ReadingApplied, ReadingHistory}
import dream_migrate/internal/error/messages.{
  database_step_error, locked_connection_error,
}
import dream_migrate/internal/migration/folder.{
  type Folder, type Migration, load_folder,
}
import dream_migrate/internal/migration/plan.{get_applied_name}
import dream_migrate/internal/migration/rows.{
  by_created_at, has_created_at, has_no_file,
}
import dream_migrate/report.{
  type ChangedFile, type SharedTimestamp, type Validation, ChangedFile,
  SharedTimestamp, Validation,
}
import dream_migrate/settings.{type Settings}
import gleam/list.{any, chunk, filter, filter_map, find, map, max}
import gleam/order.{Lt}
import gleam/result.{try}
import gleam/string.{lowercase}
import gleam/time/timestamp.{type Timestamp, compare}

/// Checks the folder of `settings` against the applied migrations, read
/// under the migration lock. It reads only, and never upgrades the
/// tables.
pub fn run_file_validation(
  database: Database(connection),
  settings: Settings,
) -> Result(Validation, Error(MigrateError)) {
  use facts <- try(load_checked_facts(database, settings))
  use folder <- try(load_folder(settings))
  Ok(validate(folder, facts.applied))
}

/// The applied migrations and the history, read under the migration lock,
/// or the error of a read that failed.
pub fn load_checked_facts(
  database: Database(connection),
  settings: Settings,
) -> Result(CheckedFacts, Error(MigrateError)) {
  case database.read_checked(settings) {
    Ok(Ok(facts)) -> Ok(facts)
    Ok(Error(failure)) -> Error(checked_failure_error(failure))
    Error(failure) -> Error(locked_connection_error(failure))
  }
}

/// Every changed file, missing file, out-of-order file and shared
/// timestamp. Stored hashes are compared in lowercase.
pub fn validate(folder: Folder, applied: List(AppliedMigration)) -> Validation {
  Validation(
    changed: filter_map(folder.migrations, find_changed_file(_, applied)),
    missing: applied
      |> filter(has_no_file(_, folder.migrations))
      |> map(get_applied_name),
    out_of_order: find_late_files(folder.migrations, applied),
    shared_timestamps: get_shared_timestamps(applied),
  )
}

fn checked_failure_error(failure: CheckedFailure) -> Error(MigrateError) {
  case failure {
    AppliedReadFailed(failure) -> database_step_error(ReadingApplied, failure)
    HistoryReadFailed(failure) -> database_step_error(ReadingHistory, failure)
  }
}

fn find_changed_file(
  migration: Migration,
  applied: List(AppliedMigration),
) -> Result(ChangedFile, Nil) {
  case find(applied, has_created_at(_, migration.created_at)) {
    Ok(row) -> compare_hash(migration, lowercase(row.sha256))
    Error(Nil) -> Error(Nil)
  }
}

fn compare_hash(
  migration: Migration,
  applied_sha256: String,
) -> Result(ChangedFile, Nil) {
  case applied_sha256 == migration.sha256 {
    True -> Error(Nil)
    False ->
      Ok(ChangedFile(
        migration: migration.name_with_timestamp,
        applied_sha256:,
        file_sha256: migration.sha256,
      ))
  }
}

fn find_late_files(
  migrations: List(Migration),
  applied: List(AppliedMigration),
) -> List(String) {
  case max(applied, by_created_at) {
    Ok(newest) ->
      migrations
      |> filter(is_pending_before(_, #(newest, applied)))
      |> map(get_migration_name)
    Error(Nil) -> []
  }
}

fn is_pending_before(
  migration: Migration,
  newest_and_applied: #(AppliedMigration, List(AppliedMigration)),
) -> Bool {
  let #(newest, applied) = newest_and_applied
  !any(applied, has_created_at(_, migration.created_at))
  && compare(migration.created_at, newest.created_at) == Lt
}

fn get_migration_name(migration: Migration) -> String {
  migration.name_with_timestamp
}

/// The timestamps that more than one applied row has, in the order of the
/// rows. The rows come oldest first, so rows of one timestamp are next to
/// each other.
fn get_shared_timestamps(
  applied: List(AppliedMigration),
) -> List(SharedTimestamp) {
  applied
  |> chunk(row_created_at)
  |> filter_map(get_shared_timestamp)
}

fn row_created_at(row: AppliedMigration) -> Timestamp {
  row.created_at
}

fn get_shared_timestamp(
  rows: List(AppliedMigration),
) -> Result(SharedTimestamp, Nil) {
  case rows {
    [first, _, ..] ->
      Ok(SharedTimestamp(
        created_at: first.created_at,
        names: map(rows, get_row_name),
      ))
    _ -> Error(Nil)
  }
}

fn get_row_name(row: AppliedMigration) -> String {
  row.name
}
