//// What a run of Dream Migrate did, and what it found.

import gleam/option.{type Option}
import gleam/time/timestamp.{type Timestamp}

/// Applied migrations that share one timestamp, which `_migrations` must
/// not hold. `names` are in the order that they were applied.
pub type SharedTimestamp {
  SharedTimestamp(created_at: Timestamp, names: List(String))
}

/// What a check of the migrations found. Nothing is wrong when every list
/// is empty.
pub type Validation {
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
  ChangedFile(migration: String, applied_sha256: String, file_sha256: String)
}

/// What a run did, in order.
pub type Report {
  Report(
    ran: List(Ran),
    /// The lock or unlock row that the run wrote, if it wrote one.
    down_lock: Option(LockChange),
  )
}

/// A lock or unlock row that a run wrote: `LockDown` or `UnlockDown`,
/// the database role that wrote it, when, and why.
pub type LockChange {
  LockChange(action: Action, by: String, at: Timestamp, reason: Option(String))
}

/// One migration or repeatable file that a run ran.
pub type Ran {
  Ran(migration: String, action: Action, outcome: Outcome)
}

/// What a history row records.
pub type Action {
  Up
  Down
  Repair
  LockDown
  UnlockDown
}

/// How a history row ended.
pub type Outcome {
  Running
  Applied
  RolledBack
  Failed
}
