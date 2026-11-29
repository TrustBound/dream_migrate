//// Lock down: a person says that down must not run on this database, for
//// example on production. A lock writes one closed lock row, with who and
//// why.

import dream_errors.{type Error}
import dream_migrate/database.{type HistoryRow}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/migration/plan.{is_down_locked}
import dream_migrate/internal/migration/run.{
  type Session, read_history, upgrade, write_lock_row,
}
import dream_migrate/report.{type LockChange, type Report, LockDown, Report}
import gleam/option.{type Option, None, Some}
import gleam/result.{map, try}

/// Writes a lock row with `reason` when down is not locked, on a locked
/// connection. It writes nothing when down is locked already.
pub fn lock_on(
  session: Session(connection),
  reason: Option(String),
) -> Result(Report, Error(MigrateError)) {
  use Nil <- try(upgrade(session))
  use history <- try(read_history(session))
  use down_lock <- try(lock_if_unlocked(session, history, reason))
  Ok(Report(ran: [], down_lock:))
}

fn lock_if_unlocked(
  session: Session(connection),
  history: List(HistoryRow),
  reason: Option(String),
) -> Result(Option(LockChange), Error(MigrateError)) {
  case is_down_locked(history) {
    True -> Ok(None)
    False -> write_lock_row(session, LockDown, reason) |> map(Some)
  }
}
