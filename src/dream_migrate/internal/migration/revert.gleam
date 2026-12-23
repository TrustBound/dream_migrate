//// Down: revert the newest applied migration by the same path as its up
//// section, inside a transaction or outside one, and log the run as a
//// down row. Repeatable files are never reverted.

import dream_errors.{type Error}
import dream_migrate/database.{type Database, DeleteApplied}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/migration/folder.{type Migration}
import dream_migrate/internal/migration/plan.{
  NothingToRevert, RevertMigration, build_down_plan,
}
import dream_migrate/internal/migration/run.{
  type Attempt, Attempt, Session, apply_attempt, init_run,
}
import dream_migrate/report.{type Ran, type Report, Down, Report}
import dream_migrate/settings.{type Settings}
import gleam/option.{None}
import gleam/result.{map, try}

/// Reverts the newest applied migration, on a locked connection. It
/// reverts nothing when no migration is applied.
pub fn apply_revert(
  settings: Settings,
  database: Database(connection),
  connection: connection,
) -> Result(Report, Error(MigrateError)) {
  let session = Session(database:, connection:)
  use state <- try(init_run(session, settings))
  use down_plan <- try(build_down_plan(
    state.folder,
    state.applied,
    state.history,
    settings,
  ))
  case down_plan {
    NothingToRevert -> Ok(Report(ran: [], down_lock: None))
    RevertMigration(migration:, down:, accepted_changed_file:) ->
      revert_attempt(migration, down, accepted_changed_file)
      |> apply_attempt(session, _, migration.transaction)
      |> map(create_report)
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

fn create_report(ran: Ran) -> Report {
  Report(ran: [ran], down_lock: None)
}
