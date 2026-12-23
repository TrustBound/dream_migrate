//// Repair: a person says that a failed run is fixed by hand, so the runs
//// that it blocks may go on. A repair writes one closed row that points at
//// the failed row, and changes no other row.

import dream_errors.{type Error}
import dream_migrate/database.{
  type Database, type HistoryRow, type NewRun, NewRun,
}
import dream_migrate/error.{
  type MigrateError, type PlanReason, AlreadyRepaired, MigrateError, NotFailed,
  PlanFault, WritingHistory,
}
import dream_migrate/internal/error/messages.{
  database_step_error, migrate_error_to_error,
}
import dream_migrate/internal/migration/rows.{is_migration_action, repairs}
import dream_migrate/internal/migration/run.{Session, load_history, upgrade}
import dream_migrate/report.{type Report, Applied, Failed, Ran, Repair, Report}
import gleam/list.{filter, find, last}
import gleam/option.{type Option, None, Some}
import gleam/result.{map_error, replace, try}

/// Writes the repair row of the newest failed up or down row of
/// `migration`, on a locked connection.
pub fn apply_repair(
  migration: String,
  reason: Option(String),
  database: Database(connection),
  connection: connection,
) -> Result(Report, Error(MigrateError)) {
  let session = Session(database:, connection:)
  use Nil <- try(upgrade(session))
  use history <- try(load_history(session))
  use failed <- try(
    find_repair_target(history, migration) |> map_error(migrate_error_to_error),
  )
  session.database.start_run(repair_run(failed, reason), session.connection)
  |> map_error(database_step_error(WritingHistory, _))
  |> replace(Report(
    ran: [Ran(migration:, action: Repair, outcome: Applied)],
    down_lock: None,
  ))
}

/// The row that a repair of `migration` points at: its newest up or down
/// row, when that row failed and has no repair yet.
pub fn find_repair_target(
  history: List(HistoryRow),
  migration: String,
) -> Result(HistoryRow, MigrateError) {
  case last(filter(history, is_run_of(_, migration))) {
    Ok(row) if row.outcome == Failed ->
      validate_repair_status(row, #(migration, history))
    Ok(_) | Error(Nil) -> Error(create_plan_error(NotFailed(migration:)))
  }
}

fn is_run_of(row: HistoryRow, migration: String) -> Bool {
  row.migration == Some(migration) && is_migration_action(row)
}

fn validate_repair_status(
  failed: HistoryRow,
  named: #(String, List(HistoryRow)),
) -> Result(HistoryRow, MigrateError) {
  let #(migration, history) = named
  case find(history, repairs(_, failed.id)) {
    Ok(repair) ->
      Error(
        create_plan_error(AlreadyRepaired(
          migration:,
          repaired_by: repair.done_by,
          repaired_at: repair.started_at,
        )),
      )
    Error(Nil) -> Ok(failed)
  }
}

fn create_plan_error(reason: PlanReason) -> MigrateError {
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
