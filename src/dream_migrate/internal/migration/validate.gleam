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
  type Folder, type Migration, read_folder,
}
import dream_migrate/internal/migration/plan.{applied_name}
import dream_migrate/report.{
  type ChangedFile, type SharedTimestamp, type Validation, ChangedFile,
  SharedTimestamp, Validation,
}
import dream_migrate/settings.{type Settings}
import gleam/list.{any, chunk, filter, filter_map, find, map, max}
import gleam/order.{type Order, Lt}
import gleam/result.{try}
import gleam/string.{lowercase}
import gleam/time/timestamp.{type Timestamp, compare}

/// Checks the folder of `settings` against the applied migrations, read
/// under the migration lock. It reads only, and never upgrades the
/// tables.
pub fn check_migrations(
  database: Database(connection),
  settings: Settings,
) -> Result(Validation, Error(MigrateError)) {
  use facts <- try(read_checked_facts(database, settings))
  use folder <- try(read_folder(settings))
  Ok(validate(folder, facts.applied))
}

/// The applied migrations and the history, read under the migration lock,
/// or the error of a read that failed.
pub fn read_checked_facts(
  database: Database(connection),
  settings: Settings,
) -> Result(CheckedFacts, Error(MigrateError)) {
  case database.read_checked(settings) {
    Ok(Ok(facts)) -> Ok(facts)
    Ok(Error(failure)) -> Error(checked_failure_error(failure))
    Error(failure) -> Error(locked_connection_error(failure))
  }
}

fn checked_failure_error(failure: CheckedFailure) -> Error(MigrateError) {
  case failure {
    AppliedReadFailed(failure) -> database_step_error(ReadingApplied, failure)
    HistoryReadFailed(failure) -> database_step_error(ReadingHistory, failure)
  }
}

/// Every changed file, missing file, out-of-order file and shared
/// timestamp. Stored hashes are compared in lowercase.
pub fn validate(folder: Folder, applied: List(AppliedMigration)) -> Validation {
  Validation(
    changed: filter_map(folder.migrations, changed_file(_, applied)),
    missing: applied
      |> filter(has_no_file(_, folder.migrations))
      |> map(applied_name),
    out_of_order: out_of_order(folder.migrations, applied),
    shared_timestamps: shared_timestamps(applied),
  )
}

fn changed_file(
  migration: Migration,
  applied: List(AppliedMigration),
) -> Result(ChangedFile, Nil) {
  case find(applied, has_created_at(_, migration.created_at)) {
    Ok(row) -> changed_hash(migration, lowercase(row.sha256))
    Error(Nil) -> Error(Nil)
  }
}

fn changed_hash(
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

fn has_created_at(row: AppliedMigration, created_at: Timestamp) -> Bool {
  row.created_at == created_at
}

fn has_no_file(row: AppliedMigration, migrations: List(Migration)) -> Bool {
  !any(migrations, is_file_of(_, row))
}

fn is_file_of(migration: Migration, row: AppliedMigration) -> Bool {
  migration.created_at == row.created_at
}

fn out_of_order(
  migrations: List(Migration),
  applied: List(AppliedMigration),
) -> List(String) {
  case max(applied, by_created_at) {
    Ok(newest) ->
      migrations
      |> filter(is_pending_before(_, #(newest, applied)))
      |> map(migration_name)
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

fn migration_name(migration: Migration) -> String {
  migration.name_with_timestamp
}

fn by_created_at(one: AppliedMigration, other: AppliedMigration) -> Order {
  compare(one.created_at, other.created_at)
}

/// The timestamps that more than one applied row has, in the order of the
/// rows. The rows come oldest first, so rows of one timestamp are next to
/// each other.
fn shared_timestamps(applied: List(AppliedMigration)) -> List(SharedTimestamp) {
  applied
  |> chunk(row_created_at)
  |> filter_map(shared_timestamp)
}

fn row_created_at(row: AppliedMigration) -> Timestamp {
  row.created_at
}

fn shared_timestamp(
  rows: List(AppliedMigration),
) -> Result(SharedTimestamp, Nil) {
  case rows {
    [first, _, ..] ->
      Ok(SharedTimestamp(
        created_at: first.created_at,
        names: map(rows, row_name),
      ))
    _ -> Error(Nil)
  }
}

fn row_name(row: AppliedMigration) -> String {
  row.name
}
