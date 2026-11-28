//// What a run of Dream Migrate did.

/// What a run did, in order.
pub type Report {
  Report(ran: List(Ran))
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
