//// Repair: a person says that a failed run is fixed by hand, so the runs
//// that it blocks may go on. A repair writes one closed row that points at
//// the failed row, and changes no other row.

import dream_errors.{type Error}
import dream_migrate/database.{type HistoryRow, type NewRun, NewRun}
import dream_migrate/error.{
  type MigrateError, type PlanReason, AlreadyRepaired, MigrateError, NotFailed,
  PlanFault, WritingHistory,
}
import dream_migrate/internal/error/messages.{
  database_step_error, migrate_error_to_error,
}
import dream_migrate/internal/migration/run.{type Session, read_history, upgrade}
import dream_migrate/report.{
  type Report, Applied, Down, Failed, Ran, Repair, Report, Up,
}
import gleam/list.{filter, find, last}
import gleam/option.{type Option, None, Some}
import gleam/result.{map_error, replace, try}

/// Writes the repair row of the newest failed up or down row of
/// `migration`, on a locked connection.
pub fn repair_on(
  session: Session(connection),
  migration: String,
  reason: Option(String),
) -> Result(Report, Error(MigrateError)) {
  use Nil <- try(upgrade(session))
  use history <- try(read_history(session))
  use failed <- try(
    repair_target(history, migration) |> map_error(migrate_error_to_error),
  )
  session.database.start_run(session.connection, repair_run(failed, reason))
  |> map_error(database_step_error(WritingHistory, _))
  |> replace(Report(
    ran: [Ran(migration:, action: Repair, outcome: Applied)],
    down_lock: None,
  ))
}

/// The row that a repair of `migration` points at: its newest up or down
/// row, when that row failed and has no repair yet.
pub fn repair_target(
  history: List(HistoryRow),
  migration: String,
) -> Result(HistoryRow, MigrateError) {
  case last(filter(history, is_run_of(_, migration))) {
    Ok(row) if row.outcome == Failed ->
      refuse_repaired(row, #(migration, history))
    _ -> Error(plan_error(NotFailed(migration:)))
  }
}

fn is_run_of(row: HistoryRow, migration: String) -> Bool {
  row.migration == Some(migration) && { row.action == Up || row.action == Down }
}

fn refuse_repaired(
  failed: HistoryRow,
  named: #(String, List(HistoryRow)),
) -> Result(HistoryRow, MigrateError) {
  let #(migration, history) = named
  case find(history, repairs(_, failed.id)) {
    Ok(repair) ->
      Error(
        plan_error(AlreadyRepaired(
          migration:,
          repaired_by: repair.done_by,
          repaired_at: repair.started_at,
        )),
      )
    Error(Nil) -> Ok(failed)
  }
}

fn repairs(row: HistoryRow, failed_id: Int) -> Bool {
  row.action == Repair && row.repairs == Some(failed_id)
}

fn plan_error(reason: PlanReason) -> MigrateError {
  MigrateError(path: None, reason: PlanFault(reason))
}

fn repair_run(failed: HistoryRow, reason: Option(String)) -> NewRun {
  NewRun(
    action: Repair,
    migration: failed.migration,
    sha256: failed.sha256,
    outcome: Applied,
    reason:,
    repairs: Some(failed.id),
    out_of_order: False,
    newest_applied: None,
    accepted_changed_file: False,
  )
}
