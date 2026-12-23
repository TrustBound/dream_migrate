//// What a database module gives Dream Migrate.
////
//// The core owns the files, the hashes, the order, the plan and every
//// safety rule. A database module owns only the SQL: it fills a
//// `Database(connection)` record, and each field returns what the
//// database did. Only the core builds errors.

import dream_errors.{type Error}
import dream_migrate/error.{type DatabaseFailure, type MigrateError}
import dream_migrate/report.{
  type Action, type Outcome, type Report, type SharedTimestamp,
}
import dream_migrate/settings.{type Settings}
import gleam/option.{type Option}
import gleam/time/timestamp.{type Timestamp}

/// The functions of a database module.
pub type Database(connection) {
  /// Supply these operations to run migrations against a database adapter.
  Database(
    /// Holds one connection, then sets the lock timeout with the statement
    /// timeout of the settings. It takes the session advisory lock, runs
    /// `next`, then unlocks. The outer error says that no connection or no
    /// lock was had, so `next` did not run.
    with_locked_connection: fn(
      Settings,
      fn(connection) -> Result(Report, Error(MigrateError)),
    ) -> Result(Result(Report, Error(MigrateError)), LockedConnectionFailure),
    /// Holds one connection, sets the session timeouts, then takes the
    /// migration lock. It reads the applied migrations with the history,
    /// then unlocks. It changes nothing, and never upgrades the tables. The
    /// outer error says that no connection or no lock was had.
    read_checked: fn(Settings) ->
      Result(Result(CheckedFacts, CheckedFailure), LockedConnectionFailure),
    /// Creates or upgrades the tables of Dream Migrate. Safe to run twice.
    upgrade_tables: fn(connection) -> Result(Nil, UpgradeFailure),
    /// The rows of `_migrations`, oldest first.
    read_applied: fn(connection) ->
      Result(List(AppliedMigration), DatabaseFailure),
    /// The rows of `_migration_history`, in id order.
    read_history: fn(connection) -> Result(List(HistoryRow), DatabaseFailure),
    /// Inserts a history row in its own transaction, and gives its id.
    start_run: fn(NewRun, connection) -> Result(Int, DatabaseFailure),
    /// Inserts a closed lock or unlock row with its reason, in its own
    /// transaction. It gives who wrote it and when, as the database
    /// recorded them.
    write_lock_row: fn(Action, Option(String), connection) ->
      Result(LockRow, DatabaseFailure),
    /// Closes a running history row once, in its own transaction.
    finish_run: fn(RunEnd, connection) -> Result(Nil, DatabaseFailure),
    /// Runs the SQL and its bookkeeping in one transaction. On a failure,
    /// nothing of it is applied.
    run_in_transaction: fn(Step, connection) -> Result(Nil, DatabaseFailure),
    /// Runs the SQL outside a transaction, then its bookkeeping and the
    /// close of its history row as applied, in one transaction.
    run_without_transaction: fn(Step, connection) -> Result(Nil, StepFailure),
  )
}

/// The applied migrations and the history, read under the migration lock
/// for a check or a status.
pub type CheckedFacts {
  /// Return the rows read while the migration lock was held.
  CheckedFacts(
    /// The rows of `_migrations`, oldest first.
    applied: List(AppliedMigration),
    /// The rows of `_migration_history`, in id order.
    history: List(HistoryRow),
  )
}

/// Which read of `read_checked` failed.
pub type CheckedFailure {
  /// The applied migrations could not be read.
  AppliedReadFailed(DatabaseFailure)
  /// The history could not be read.
  HistoryReadFailed(DatabaseFailure)
}

/// Why the tables were not upgraded. Either way nothing was changed.
pub type UpgradeFailure {
  /// `_migrations` has rows that share a timestamp.
  SharedTimestamps(List(SharedTimestamp))
  /// The database refused the upgrade.
  UpgradeFailed(DatabaseFailure)
}

/// Why `with_locked_connection` did not run its function.
pub type LockedConnectionFailure {
  /// The connection could not be opened.
  ConnectFailed(DatabaseFailure)
  /// The config of the connection is not valid, so nothing was started.
  ConfigInvalid(DatabaseFailure)
  /// The migration lock was not had within the lock timeout.
  LockTimedOut(DatabaseFailure)
}

/// The SQL of a migration, the change to `_migrations` that goes with it,
/// and the running history row of the attempt.
pub type Step {
  /// Execute this SQL together with the requested bookkeeping.
  Step(sql: String, bookkeeping: Bookkeeping, history_id: Int)
}

/// The change to `_migrations` that goes with the SQL of a step.
pub type Bookkeeping {
  /// After up: insert the row of the migration.
  InsertApplied(name: String, sha256: String, created_at: Timestamp)
  /// After down: delete the row of the migration.
  DeleteApplied(created_at: Timestamp)
  /// A repeatable file: `_migrations` does not change.
  NoBookkeeping
}

/// Where a step outside a transaction failed.
pub type StepFailure {
  /// The SQL failed. The database may be half changed.
  SectionFailed(DatabaseFailure)
  /// The SQL was applied, but its bookkeeping failed.
  BookkeepingFailed(DatabaseFailure)
}

/// A row of `_migrations`.
pub type AppliedMigration {
  /// Record the file identity and hash stored when the migration ran.
  AppliedMigration(
    name: String,
    sha256: String,
    created_at: Timestamp,
    applied_at: Timestamp,
  )
}

/// A row of `_migration_history`.
pub type HistoryRow {
  /// Use the stored id to relate a run to a later repair.
  HistoryRow(
    id: Int,
    action: Action,
    migration: Option(String),
    sha256: Option(String),
    started_at: Timestamp,
    finished_at: Option(Timestamp),
    done_by: String,
    outcome: Outcome,
    sql_state: Option(String),
    error: Option(String),
    reason: Option(String),
    repairs: Option(Int),
    out_of_order: Bool,
    newest_applied: Option(String),
    accepted_changed_file: Bool,
    settled_by_next_run: Bool,
  )
}

/// The history row that `start_run` inserts: `Running` for up or down,
/// `Applied` for repair, lock_down and unlock_down.
pub type NewRun {
  /// Open a history entry before executing a migration.
  NewRun(
    action: Action,
    migration: Option(String),
    sha256: Option(String),
    outcome: Outcome,
    reason: Option(String),
    repairs: Option(Int),
    out_of_order: Bool,
    newest_applied: Option(String),
    accepted_changed_file: Bool,
  )
}

/// Who wrote a lock or unlock row, and when: `current_user` with the
/// `started_at` of the row.
pub type LockRow {
  /// Return the role and time recorded for this lock change.
  LockRow(done_by: String, started_at: Timestamp)
}

/// How `finish_run` closes the history row `id`.
pub type RunEnd {
  /// Close the history entry for this run with its outcome.
  RunEnd(
    id: Int,
    outcome: Outcome,
    failure: Option(DatabaseFailure),
    settled_by_next_run: Bool,
  )
}
