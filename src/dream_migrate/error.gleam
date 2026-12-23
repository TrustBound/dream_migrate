//// The errors of Dream Migrate.
////
//// A failure is a `dream_errors.Error(MigrateError)`. The dream_errors
//// variant says what kind of failure it is: `Invalid` for a migration file
//// or folder that breaks a rule, `Failed` for a file or folder that cannot
//// be read. The `MigrateError` cause keeps the path and the exact reason.
//// The accessors of this module read the details in one call:
////
//// ### Find where a migration needs a fix <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/fault_location.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
////
//// ```gleam
//// import dream_errors.{type Error}
//// import dream_migrate/error.{
////   type MigrateError, get_line_number, get_migration_path,
//// }
//// import gleam/int.{to_string}
//// import gleam/option.{Some}
////
//// /// Where a migration needs a fix, for a log line.
//// pub fn fault_location(error: Error(MigrateError)) -> String {
////   case get_migration_path(error), get_line_number(error) {
////     Some(path), Some(line) -> path <> " line " <> to_string(line)
////     Some(path), _ -> path
////     _, _ -> "no migration file"
////   }
//// }
//// ```

import dream_errors.{type Error, get_cause}
import dream_migrate/report.{type SharedTimestamp}
import gleam/option.{type Option, None, Some}
import gleam/time/timestamp.{type Timestamp}

/// Everything that is known about a failure of Dream Migrate.
pub type MigrateError {
  /// Keep the typed reason and the file path when one is known.
  MigrateError(
    /// The path of the migration file, or of the migration folder, that the
    /// failure belongs to. `None` for a failure of the database that
    /// belongs to no file.
    path: Option(String),
    /// What went wrong.
    reason: Reason,
  )
}

/// Whether the SQL of a migration runs inside a transaction.
pub type Transaction {
  /// The SQL runs inside one transaction. This is the default.
  InTransaction
  /// The SQL runs outside a transaction. The up line of the file is
  /// `--- migration:up:disable_transaction`.
  NoTransaction
}

/// What the database said about a statement that it refused. A database
/// module of Dream Migrate fills it from the error of its driver.
pub type DatabaseFailure {
  /// Retain the database message and the diagnostic fields it supplied.
  DatabaseFailure(
    /// The SQLSTATE code, for example `"25001"`, if the database sent one.
    sql_state: Option(String),
    /// The message of the database.
    message: String,
    /// The detail of the database, if any.
    detail: Option(String),
    /// The hint of the database, if any.
    hint: Option(String),
    /// The position in the SQL where the fault is, counted in characters
    /// from 1, if the database sent one.
    position: Option(Int),
    /// The whole failure as one line of text, for logs.
    described: String,
  )
}

/// The step of a run where the database failed, outside the SQL of a
/// migration.
pub type DatabaseStep {
  /// Starting the connection pool from the config.
  StartingPool
  /// Opening the connection.
  Connecting
  /// Taking the migration lock.
  TakingLock
  /// Creating or upgrading the tables of Dream Migrate.
  UpgradingTables
  /// Reading the applied migrations.
  ReadingApplied
  /// Reading the history.
  ReadingHistory
  /// Writing a history row.
  WritingHistory
}

/// What went wrong, by the family of the fault.
pub type Reason {
  /// A migration file breaks the file format, or a rule for one file.
  FileFault(FileReason)
  /// The migration folder, or a file in it, cannot be read or breaks a
  /// rule of the folder.
  FolderFault(FolderReason)
  /// The plan of a run refuses to run.
  PlanFault(PlanReason)
  /// The database refused a migration or a step of a run.
  DatabaseFault(DatabaseReason)
}

/// A migration file breaks the file format, or a rule for one file.
pub type FileReason {

  /// The file has no `--- migration:up` line before its first SQL. `line`
  /// is the first line with text, or the last line of a file with no text.
  MissingUpMarker(line: Int)
  /// A line starts with `--- migration:` but is not a marker that Dream
  /// Migrate knows.
  UnknownMarker(line: Int, marker: String)
  /// A known marker is in the wrong place, for example a second
  /// `--- migration:up` line.
  MarkerOutOfPlace(line: Int, marker: String)
  /// The up section has no SQL. `line` is the line of its marker.
  EmptyUpSection(line: Int)
  /// The down section has no SQL. `line` is the line of its marker.
  EmptyDownSection(line: Int)
  /// The file ends before its `--- migration:end` line. `line` is the last
  /// line of the file.
  MissingEndMarker(line: Int)
  /// The file has text after its `--- migration:end` line.
  TextAfterEndMarker(line: Int)
  /// A migration file has no down section. Either missing down sections
  /// are not allowed, or down was asked to revert this migration.
  MissingDownSection
}

/// The migration folder, or a file in it, cannot be read or breaks a rule of the folder.
pub type FolderReason {
  /// The folder could not be listed. `reason` is the reason of the
  /// operating system, for example `"enoent"`.
  FolderNotRead(reason: String)
  /// The file could not be read. `reason` is the reason of the operating
  /// system, for example `"eacces"`.
  FileNotRead(reason: String)
  /// A new migration file could not be written. `reason` is the reason
  /// of the operating system, for example `"eexist"` for a file that is
  /// there already.
  FileNotWritten(reason: String)
  /// The file is not UTF-8 text.
  FileNotText
  /// The name of a migration file is not a timestamp, a hyphen, then a
  /// name of lowercase letters, digits and underscores, ending in `.sql`,
  /// for example `20260101090000-create_widgets.sql`. The
  /// timestamp is a real UTC date and time, written `YYYYMMDDHHMMSS`.
  BadMigrationName
  /// The name of a repeatable file is not a number, an underscore, then a
  /// name of lowercase letters, digits and underscores, ending in `.sql`,
  /// for example `1_widget_kinds.sql`.
  BadRepeatableName
  /// The migration folder holds a folder that is not `repeatable`, or the
  /// `repeatable` folder holds a folder.
  UnexpectedFolder
  /// Two migration files have the same timestamp. `other_path` is the
  /// file that comes first in name order.
  SameTimestamp(other_path: String)
  /// Two repeatable files have the same number. `other_path` is the file
  /// that comes first in name order.
  SameRepeatableNumber(other_path: String)
  /// A repeatable file has a down section. A repeatable file is never
  /// reverted.
  DownSectionInRepeatable
  /// A repeatable file has the up line
  /// `--- migration:up:disable_transaction`. A repeatable file always runs
  /// in its own transaction.
  RepeatableWithoutTransaction
}

/// The plan of a run refuses to run.
pub type PlanReason {
  /// A migration that ran outside a transaction failed earlier and is not
  /// repaired. Every run stops until it is repaired.
  BlockedByFailedRun(history_id: Int, migration: String)
  /// The file of an applied migration changed after it was applied.
  ChangedAfterApplied(applied_sha256: String, file_sha256: String)
  /// A migration is applied, but its file is not in the migration folder.
  /// The path of the error is the path that the file should have.
  AppliedFileMissing(migration: String, folder: String)
  /// A pending migration is older than the newest applied migration.
  /// `newest_applied` is the name of that migration with its timestamp,
  /// for example `20260102090000-add_widget_colors`.
  OutOfOrder(newest_applied: String)
  /// Down is locked on this database, and the settings do not allow down
  /// while it is locked. `locked_by` is the database role that locked it,
  /// and `locked_reason` the reason of the lock, if it has one.
  DownLocked(
    locked_by: String,
    locked_at: Timestamp,
    locked_reason: Option(String),
  )
  /// A repair names a migration whose newest run did not fail.
  NotFailed(migration: String)
  /// A repair names a migration whose failed run is repaired already.
  AlreadyRepaired(
    migration: String,
    repaired_by: String,
    repaired_at: Timestamp,
  )
}

/// The database refused a migration or a step of a run.
pub type DatabaseReason {
  /// The database refused the SQL of a migration. `transaction` says
  /// whether the SQL ran inside a transaction.
  MigrationFailed(transaction: Transaction, failure: DatabaseFailure)
  /// The SQL of a migration that runs outside a transaction was applied,
  /// but the database failed to record it. The history row is failed and
  /// blocks every run until the migration is repaired.
  MigrationNotRecorded(failure: DatabaseFailure)
  /// The database failed at a step of the run that belongs to no file.
  DatabaseStepFailed(step: DatabaseStep, failure: DatabaseFailure)
  /// `_migrations` has rows that share a timestamp, so its tables were not
  /// upgraded, and nothing was changed.
  AppliedRowsShareTimestamp(rows: List(SharedTimestamp))
}

/// The SQLSTATE that PostgreSQL gives a statement that cannot run inside a
/// transaction block, `active_sql_transaction`.
const active_sql_transaction = "25001"

const split_hint_text =
  "This file runs outside a transaction and holds more than one statement. Put each statement in its own file."

/// The path of the migration file, or of the migration folder, that the
/// error belongs to. `None` for an error that has no cause.
///
/// ### Find where a migration needs a fix <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/fault_location.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{
///   type MigrateError, get_line_number, get_migration_path,
/// }
/// import gleam/int.{to_string}
/// import gleam/option.{Some}
///
/// /// Where a migration needs a fix, for a log line.
/// pub fn fault_location(error: Error(MigrateError)) -> String {
///   case get_migration_path(error), get_line_number(error) {
///     Some(path), Some(line) -> path <> " line " <> to_string(line)
///     Some(path), _ -> path
///     _, _ -> "no migration file"
///   }
/// }
/// ```
pub fn get_migration_path(error: Error(MigrateError)) -> Option(String) {
  get_cause(error)
  |> get_error_path
}

/// The line of the migration file where the fault is, counted from 1, for
/// a file that breaks the file format. `None` for every other error.
///
/// ### Find where a migration needs a fix <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/fault_location.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{
///   type MigrateError, get_line_number, get_migration_path,
/// }
/// import gleam/int.{to_string}
/// import gleam/option.{Some}
///
/// /// Where a migration needs a fix, for a log line.
/// pub fn fault_location(error: Error(MigrateError)) -> String {
///   case get_migration_path(error), get_line_number(error) {
///     Some(path), Some(line) -> path <> " line " <> to_string(line)
///     Some(path), _ -> path
///     _, _ -> "no migration file"
///   }
/// }
/// ```
pub fn get_line_number(error: Error(MigrateError)) -> Option(Int) {
  get_cause(error)
  |> format_reason_line
}

/// What the database said, for a migration or a step of a run that the
/// database refused. `None` for every other error.
///
/// ### Read the SQLSTATE of a failed migration <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/failed_sql_state.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{
///   type DatabaseFailure, type MigrateError, get_database_failure,
/// }
/// import gleam/option.{type Option, then}
///
/// /// The SQLSTATE of a migration that the database refused.
/// pub fn failed_sql_state(error: Error(MigrateError)) -> Option(String) {
///   get_database_failure(error)
///   |> then(sql_state)
/// }
///
/// fn sql_state(failure: DatabaseFailure) -> Option(String) {
///   failure.sql_state
/// }
/// ```
pub fn get_database_failure(
  error: Error(MigrateError),
) -> Option(DatabaseFailure) {
  get_cause(error)
  |> get_reason_failure
}

/// What to do about a migration that runs outside a transaction and holds
/// more than one statement. The database runs such a file as one
/// transaction block, so a statement like `CREATE INDEX CONCURRENTLY`
/// fails with SQLSTATE 25001. The hint says to put each statement in its
/// own file. `None` for every other error.
///
/// ### Show the split hint with the message <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/failure_text.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error, get_message}
/// import dream_migrate/error.{type MigrateError, split_hint}
/// import gleam/option.{None, Some}
///
/// /// The text that a developer reads for a failed migration, with the hint
/// /// to split the file when there is one.
/// pub fn failure_text(error: Error(MigrateError)) -> String {
///   case split_hint(error) {
///     Some(hint) -> get_message(error) <> "\n" <> hint
///     None -> get_message(error)
///   }
/// }
/// ```
pub fn split_hint(error: Error(MigrateError)) -> Option(String) {
  case get_database_failure_details(error) {
    Some(#(NoTransaction, DatabaseFailure(sql_state: Some(sql_state), ..)))
      if sql_state == active_sql_transaction
    -> Some(split_hint_text)
    _ -> None
  }
}

fn get_error_path(error: MigrateError) -> Option(String) {
  error.path
}

fn format_reason_line(error: MigrateError) -> Option(Int) {
  case error.reason {
    FileFault(reason) -> format_file_reason_line(reason)
    FolderFault(..) | PlanFault(..) | DatabaseFault(..) -> None
  }
}

fn format_file_reason_line(reason: FileReason) -> Option(Int) {
  case reason {
    MissingUpMarker(line:)
    | UnknownMarker(line:, ..)
    | MarkerOutOfPlace(line:, ..)
    | EmptyUpSection(line:)
    | EmptyDownSection(line:)
    | MissingEndMarker(line:)
    | TextAfterEndMarker(line:) -> Some(line)
    MissingDownSection -> None
  }
}

fn get_reason_failure(error: MigrateError) -> Option(DatabaseFailure) {
  case error.reason {
    DatabaseFault(reason) -> create_database_reason_failure(reason)
    FileFault(..) | FolderFault(..) | PlanFault(..) -> None
  }
}

fn create_database_reason_failure(
  reason: DatabaseReason,
) -> Option(DatabaseFailure) {
  case reason {
    MigrationFailed(failure:, ..)
    | MigrationNotRecorded(failure:)
    | DatabaseStepFailed(failure:, ..) -> Some(failure)
    AppliedRowsShareTimestamp(..) -> None
  }
}

fn get_database_failure_details(
  error: Error(MigrateError),
) -> Option(#(Transaction, DatabaseFailure)) {
  get_cause(error)
  |> get_transaction_failure
}

fn get_transaction_failure(
  error: MigrateError,
) -> Option(#(Transaction, DatabaseFailure)) {
  case error.reason {
    DatabaseFault(MigrationFailed(transaction:, failure:)) ->
      Some(#(transaction, failure))
    _ -> None
  }
}
