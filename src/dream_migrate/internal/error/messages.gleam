//// The kind and the message of each error of Dream Migrate.

import dream_errors.{type Error, Conflict, Failed, Invalid, Timeout, Unavailable}
import dream_migrate/database.{
  type LockedConnectionFailure, ConfigInvalid, ConnectFailed, LockTimedOut,
}
import dream_migrate/error.{
  type DatabaseFailure, type DatabaseReason, type DatabaseStep, type FileReason,
  type FolderReason, type MigrateError, type PlanReason, type Reason,
  AlreadyRepaired, AppliedFileMissing, AppliedRowsShareTimestamp,
  BadMigrationName, BadRepeatableName, BlockedByFailedRun, ChangedAfterApplied,
  Connecting, DatabaseFault, DatabaseStepFailed, DownLocked,
  DownSectionInRepeatable, EmptyDownSection, EmptyUpSection, FileFault,
  FileNotRead, FileNotText, FileNotWritten, FolderFault, FolderNotRead,
  MarkerOutOfPlace, MigrateError, MigrationFailed, MigrationNotRecorded,
  MissingDownSection, MissingEndMarker, MissingUpMarker, NotFailed, OutOfOrder,
  PlanFault, ReadingApplied, ReadingHistory, RepeatableWithoutTransaction,
  SameRepeatableNumber, SameTimestamp, StartingPool, TakingLock,
  TextAfterEndMarker, UnexpectedFolder, UnknownMarker, UpgradingTables,
  WritingHistory,
}
import dream_migrate/report.{type SharedTimestamp}
import gleam/int.{to_string}
import gleam/list.{map}
import gleam/option.{type Option, None, Some}
import gleam/string.{join}
import gleam/time/calendar.{utc_offset}
import gleam/time/timestamp.{
  type Timestamp, from_unix_seconds, to_rfc3339, to_unix_seconds_and_nanoseconds,
}

/// The dream_errors value of an error, with the kind of its reason:
///
/// - `Invalid`: a config that is not valid, a file or folder that breaks a
///   rule, an out-of-order file, or a repair of a migration that did not fail.
/// - `Unavailable`: the database could not be reached.
/// - `Timeout`: the migration lock was not had in time.
/// - `Conflict`: any other refusal of the plan, or applied rows that share
///   a timestamp.
/// - `Failed`: a file or folder that cannot be read or written, or any
///   other database failure.
pub fn migrate_error_to_error(error: MigrateError) -> Error(MigrateError) {
  let message = location(error.path) <> format_reason_message(error.reason)
  classify_error(error, message)
}

/// The error of applied rows that share a timestamp.
pub fn shared_timestamps_error(
  rows: List(SharedTimestamp),
) -> Error(MigrateError) {
  migrate_error_to_error(MigrateError(
    path: None,
    reason: DatabaseFault(AppliedRowsShareTimestamp(rows:)),
  ))
}

/// The error of a step of a run where the database failed.
pub fn database_step_error(
  step: DatabaseStep,
  failure: DatabaseFailure,
) -> Error(MigrateError) {
  migrate_error_to_error(MigrateError(
    path: None,
    reason: DatabaseFault(DatabaseStepFailed(step:, failure:)),
  ))
}

/// The error of `with_locked_connection` when it did not run its function.
pub fn locked_connection_error(
  failure: LockedConnectionFailure,
) -> Error(MigrateError) {
  case failure {
    ConnectFailed(failure) -> database_step_error(Connecting, failure)
    ConfigInvalid(failure) -> database_step_error(StartingPool, failure)
    LockTimedOut(failure) -> database_step_error(TakingLock, failure)
  }
}

/// Who wrote a lock or unlock row of down, when, and why, for example
/// `(by migrator at 2026-12-01T09:14:03Z, reason "production")`. With no
/// reason, the reason part is left out. The time has whole seconds.
pub fn format_lock_by_text(
  by: String,
  at: Timestamp,
  reason: Option(String),
) -> String {
  "(by "
  <> by
  <> " at "
  <> format_whole_seconds_text(at)
  <> format_lock_reason_text(reason)
  <> ")"
}

fn classify_error(error: MigrateError, message: String) -> Error(MigrateError) {
  case error.reason {
    DatabaseFault(DatabaseStepFailed(step: StartingPool, ..)) ->
      Invalid(message, error)
    DatabaseFault(DatabaseStepFailed(step: Connecting, ..)) ->
      Unavailable(message, error)
    DatabaseFault(DatabaseStepFailed(step: TakingLock, ..)) ->
      Timeout(message, error)
    DatabaseFault(AppliedRowsShareTimestamp(..)) -> Conflict(message, error)
    DatabaseFault(..) -> Failed(message, error)
    PlanFault(OutOfOrder(..)) | PlanFault(NotFailed(..)) ->
      Invalid(message, error)
    PlanFault(..) -> Conflict(message, error)
    FolderFault(FolderNotRead(..))
    | FolderFault(FileNotRead(..))
    | FolderFault(FileNotWritten(..)) -> Failed(message, error)
    FileFault(..) | FolderFault(..) -> Invalid(message, error)
  }
}

fn location(path: Option(String)) -> String {
  case path {
    Some(path) -> path
    None -> ""
  }
}

fn format_reason_message(reason: Reason) -> String {
  case reason {
    FileFault(reason) -> format_file_message(reason)
    FolderFault(reason) -> format_folder_message(reason)
    PlanFault(reason) -> format_plan_message(reason)
    DatabaseFault(reason) -> format_database_message(reason)
  }
}

fn format_file_message(reason: FileReason) -> String {
  case reason {
    MissingUpMarker(line:) ->
      format_at_line(
        line,
        "the file needs the line --- migration:up before its SQL",
      )
    UnknownMarker(line:, marker:) ->
      format_at_line(
        line,
        marker <> " is not a marker that Dream Migrate knows",
      )
    MarkerOutOfPlace(line:, marker:) ->
      format_at_line(line, marker <> " is out of place")
    EmptyUpSection(line:) -> format_at_line(line, "the up section has no SQL")
    EmptyDownSection(line:) ->
      format_at_line(line, "the down section has no SQL")
    MissingEndMarker(line:) ->
      format_at_line(line, "the file ends before its --- migration:end line")
    TextAfterEndMarker(line:) ->
      format_at_line(line, "only blank lines may follow --- migration:end")
    MissingDownSection -> ": the file has no --- migration:down section"
  }
}

fn format_folder_message(reason: FolderReason) -> String {
  case reason {
    FolderNotRead(reason:) -> ": the folder cannot be read (" <> reason <> ")"
    FileNotRead(reason:) -> ": the file cannot be read (" <> reason <> ")"
    FileNotWritten(reason:) -> ": the file cannot be written (" <> reason <> ")"
    FileNotText -> ": the file is not UTF-8 text"
    BadMigrationName ->
      ": a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql"
    BadRepeatableName ->
      ": a repeatable file is named {number}_{name}.sql, for example 1_widget_kinds.sql"
    UnexpectedFolder ->
      ": a migration folder holds only migration files and the folder repeatable, which holds only files"
    SameTimestamp(other_path:) ->
      ": has the same timestamp as "
      <> other_path
      <> ", so give one of them a new timestamp"
    SameRepeatableNumber(other_path:) ->
      ": has the same number as "
      <> other_path
      <> ", so give one of them a new number"
    DownSectionInRepeatable ->
      ": a repeatable file has no --- migration:down section, because it is never reverted"
    RepeatableWithoutTransaction ->
      ": a repeatable file always runs in a transaction, so its up line is --- migration:up"
  }
}

fn format_plan_message(reason: PlanReason) -> String {
  case reason {
    BlockedByFailedRun(history_id:, migration:) ->
      "blocked by a failed migration: "
      <> migration
      <> " (history row "
      <> to_string(history_id)
      <> ") ran outside a transaction and may be half applied. Fix the database, then repair the migration"
    ChangedAfterApplied(applied_sha256:, file_sha256:) ->
      ": changed after it was applied (applied sha256 "
      <> applied_sha256
      <> ", file now "
      <> file_sha256
      <> "). Restore the file from git, or revert the migration with changed files accepted"
    AppliedFileMissing(migration:, folder:) ->
      ": "
      <> migration
      <> " was applied, but its file is missing from "
      <> folder
      <> ". Restore it from git"
    OutOfOrder(newest_applied:) ->
      ": is older than the newest applied migration, "
      <> newest_applied
      <> ". Give it a new timestamp, or allow out of order"
    DownLocked(locked_by:, locked_at:, locked_reason:) ->
      "down is locked on this database "
      <> format_lock_by_text(locked_by, locked_at, locked_reason)
      <> ", so nothing was reverted. Allow locked down to revert anyway, or unlock down"
    NotFailed(migration:) ->
      migration <> " has no failed run to repair, so nothing was written"
    AlreadyRepaired(migration:, repaired_by:, repaired_at:) ->
      migration
      <> " was already repaired by "
      <> repaired_by
      <> " at "
      <> to_rfc3339(repaired_at, utc_offset)
  }
}

fn format_database_message(reason: DatabaseReason) -> String {
  case reason {
    MigrationFailed(failure:, ..) ->
      ": the database refused the migration: " <> failure.described
    MigrationNotRecorded(failure:) ->
      ": the SQL was applied, but it was not recorded: "
      <> failure.described
      <> ". Check the database before you repair this migration"
    DatabaseStepFailed(step:, failure:) ->
      format_step_message(step) <> ": " <> failure.described
    AppliedRowsShareTimestamp(rows:) ->
      "these applied migrations share a timestamp, so nothing was changed: "
      <> join(map(rows, format_shared_timestamp_text), "; ")
      <> ". Give each applied migration its own timestamp in _migrations"
  }
}

fn format_shared_timestamp_text(row: SharedTimestamp) -> String {
  to_rfc3339(row.created_at, utc_offset) <> " " <> join(row.names, " and ")
}

fn format_at_line(line: Int, message: String) -> String {
  ":" <> to_string(line) <> ": " <> message
}

fn format_step_message(step: DatabaseStep) -> String {
  case step {
    StartingPool -> "could not start the database pool"
    Connecting -> "could not connect to the database"
    TakingLock ->
      "could not take the migration lock in time, so another run may be applying migrations"
    UpgradingTables -> "could not upgrade the tables of Dream Migrate"
    ReadingApplied -> "could not read the applied migrations"
    ReadingHistory -> "could not read the migration history"
    WritingHistory -> "could not write the migration history"
  }
}

fn format_lock_reason_text(reason: Option(String)) -> String {
  case reason {
    Some(reason) -> ", reason \"" <> reason <> "\""
    None -> ""
  }
}

fn format_whole_seconds_text(at: Timestamp) -> String {
  let #(seconds, _nanoseconds) = to_unix_seconds_and_nanoseconds(at)
  to_rfc3339(from_unix_seconds(seconds), utc_offset)
}
