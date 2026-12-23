//// What a run of Dream Migrate did, and what it found.

import gleam/option.{type Option}
import gleam/time/timestamp.{type Timestamp}

/// Applied migrations that share one timestamp, which `_migrations` must
/// not hold. `names` are in the order that they were applied.
pub type SharedTimestamp {
  /// Group the applied files that have the same creation time.
  SharedTimestamp(created_at: Timestamp, names: List(String))
}

/// What a check of the migrations found. Nothing is wrong when every list
/// is empty.
pub type Validation {
  /// Inspect each list to see which files need attention.
  Validation(
    /// Applied migrations whose file changed after they were applied.
    changed: List(ChangedFile),
    /// Applied migrations whose file is not in the folder.
    missing: List(String),
    /// Pending migrations that are older than the newest applied one.
    out_of_order: List(String),
    /// Applied migrations that share a timestamp.
    shared_timestamps: List(SharedTimestamp),
  )
}

/// An applied migration whose file changed after it was applied. Both
/// hashes are in lowercase.
pub type ChangedFile {
  /// Compare the applied digest with the current digest of this file.
  ChangedFile(migration: String, applied_sha256: String, file_sha256: String)
}

/// What a run did, in order.
pub type Report {
  /// Read the runs in execution order and any change to the down lock.
  Report(
    ran: List(Ran),
    /// The lock or unlock row that the run wrote, if it wrote one.
    down_lock: Option(LockChange),
  )
}

/// A lock or unlock row that a run wrote: `LockDown` or `UnlockDown`,
/// the database role that wrote it, when, and why.
pub type LockChange {
  /// Identify the role that changed the lock and when it did so.
  LockChange(action: Action, by: String, at: Timestamp, reason: Option(String))
}

/// One migration or repeatable file that a run ran.
pub type Ran {
  /// Identify a migration and the result of the requested action.
  Ran(migration: String, action: Action, outcome: Outcome)
}

/// What a history row records.
pub type Action {
  /// Apply a pending migration or rerun a changed repeatable file.
  Up
  /// Revert a previously applied migration.
  Down
  /// Acknowledge a failed run after repairing it manually.
  Repair
  /// Prevent subsequent down migrations.
  LockDown
  /// Permit down migrations again.
  UnlockDown
}

/// How a history row ended.
pub type Outcome {
  /// The history entry has no final result yet.
  Running
  /// The operation finished successfully.
  Applied
  /// The database rolled back the operation.
  RolledBack
  /// The operation failed without a confirmed rollback.
  Failed
}
