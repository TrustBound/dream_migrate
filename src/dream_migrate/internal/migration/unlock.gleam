//// Unlock down: a person says that down may run on this database again,
//// for example on a copy of production restored somewhere else. An
//// unlock writes one closed unlock row, with who and why.

import dream_errors.{type Error}
import dream_migrate/database.{type Database, type HistoryRow}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/migration/plan.{is_down_locked}
import dream_migrate/internal/migration/run.{
  type Session, Session, load_history, save_lock_row, upgrade,
}
import dream_migrate/report.{type LockChange, type Report, Report, UnlockDown}
import gleam/option.{type Option, None, Some}
import gleam/result.{map, try}

/// Writes an unlock row with `reason` when down is locked, on a locked
/// connection. It writes nothing when down is not locked.
pub fn remove_lock(
  reason: Option(String),
  database: Database(connection),
  connection: connection,
) -> Result(Report, Error(MigrateError)) {
  let session = Session(database:, connection:)
  use Nil <- try(upgrade(session))
  use history <- try(load_history(session))
  use down_lock <- try(remove_lock_if_locked(session, history, reason))
  Ok(Report(ran: [], down_lock:))
}

fn remove_lock_if_locked(
  session: Session(connection),
  history: List(HistoryRow),
  reason: Option(String),
) -> Result(Option(LockChange), Error(MigrateError)) {
  case is_down_locked(history) {
    True -> save_lock_row(session, UnlockDown, reason) |> map(Some)
    False -> Ok(None)
  }
}
