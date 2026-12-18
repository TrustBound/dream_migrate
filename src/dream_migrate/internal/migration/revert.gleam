//// Down: revert the newest applied migration by the same path as its up
//// section, inside a transaction or outside one, and log the run as a
//// down row. Repeatable files are never reverted.

import dream_errors.{type Error}
import dream_migrate/database.{DeleteApplied}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/migration/folder.{type Migration}
import dream_migrate/internal/migration/plan.{
  NothingToRevert, RevertMigration, plan_down,
}
import dream_migrate/internal/migration/run.{
  type Attempt, type Session, Attempt, prepare_run, run_attempt,
}
import dream_migrate/report.{type Ran, type Report, Down, Report}
import dream_migrate/settings.{type Settings}
import gleam/option.{None}
import gleam/result.{map, try}

/// Reverts the newest applied migration, on a locked connection. It
/// reverts nothing when no migration is applied.
pub fn revert_on(
  session: Session(connection),
  settings: Settings,
) -> Result(Report, Error(MigrateError)) {
  use state <- try(prepare_run(session, settings))
  use down_plan <- try(plan_down(
    state.folder,
    state.applied,
    state.history,
    settings,
  ))
  case down_plan {
    NothingToRevert -> Ok(Report(ran: [], down_lock: None))
    RevertMigration(migration:, down:, accepted_changed_file:) ->
      revert_attempt(migration, down, accepted_changed_file)
      |> run_attempt(session, _, migration.transaction)
      |> map(report_of)
  }
}

fn revert_attempt(
  migration: Migration,
  down: String,
  accepted_changed_file: Bool,
) -> Attempt {
  Attempt(
    path: migration.path,
    name: migration.name_with_timestamp,
    action: Down,
    sha256: migration.sha256,
    sql: down,
    bookkeeping: DeleteApplied(created_at: migration.created_at),
    out_of_order_after: None,
    accepted_changed_file:,
  )
}

fn report_of(ran: Ran) -> Report {
  Report(ran: [ran], down_lock: None)
}
