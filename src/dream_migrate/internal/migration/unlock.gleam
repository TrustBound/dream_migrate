//// Unlock down: a person says that down may run on this database again,
//// for example on a copy of production restored somewhere else. An
//// unlock writes one closed unlock row, with who and why.

import dream_errors.{type Error}
import dream_migrate/database.{type HistoryRow}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/migration/plan.{is_down_locked}
import dream_migrate/internal/migration/run.{
  type Session, read_history, upgrade, write_lock_row,
}
import dream_migrate/report.{type LockChange, type Report, Report, UnlockDown}
import gleam/option.{type Option, None, Some}
import gleam/result.{map, try}

/// Writes an unlock row with `reason` when down is locked, on a locked
/// connection. It writes nothing when down is not locked.
pub fn unlock_on(
  session: Session(connection),
  reason: Option(String),
) -> Result(Report, Error(MigrateError)) {
  use Nil <- try(upgrade(session))
  use history <- try(read_history(session))
  use down_lock <- try(unlock_if_locked(session, history, reason))
  Ok(Report(ran: [], down_lock:))
}

fn unlock_if_locked(
  session: Session(connection),
  history: List(HistoryRow),
  reason: Option(String),
) -> Result(Option(LockChange), Error(MigrateError)) {
  case is_down_locked(history) {
    True -> write_lock_row(session, UnlockDown, reason) |> map(Some)
    False -> Ok(None)
  }
}
