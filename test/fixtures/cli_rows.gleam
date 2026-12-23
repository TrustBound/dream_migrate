//// Stored facts for command-line scenarios. Read and write callbacks
//// see the same snapshot, including during a post-command status read.

import dream_migrate/database.{type HistoryRow, HistoryRow}
import dream_migrate/report.{Failed, LockDown, UnlockDown}
import fixtures/plan_inputs.{day_one, day_two, history_row}
import gleam/option.{None, Some}

pub fn lock_row() -> HistoryRow {
  HistoryRow(
    ..history_row(),
    action: LockDown,
    migration: None,
    started_at: day_one(),
    finished_at: Some(day_one()),
  )
}

pub fn unlock_row() -> HistoryRow {
  HistoryRow(
    ..history_row(),
    action: UnlockDown,
    migration: None,
    started_at: day_two(),
    finished_at: Some(day_two()),
    done_by: "dara",
    reason: Some("staging copy of production"),
  )
}

pub fn failed_row(name: String) -> HistoryRow {
  HistoryRow(..history_row(), id: 412, migration: Some(name), outcome: Failed)
}

pub fn removed_row() -> HistoryRow {
  HistoryRow(..history_row(), migration: Some("repeatable/4_old_settings"))
}
