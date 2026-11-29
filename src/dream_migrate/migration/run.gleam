//// One run of up on a locked connection: upgrade the tables, read the
//// folder and the database, plan, and apply each pending migration.

import dream_errors.{type Error}
import dream_migrate/database.{
  type Database, type NewRun, type Step, type StepFailure, type UpgradeFailure,
  BookkeepingFailed, InsertApplied, NewRun, RunEnd, SectionFailed,
  SharedTimestamps, Step, UpgradeFailed,
}
import dream_migrate/error.{
  type DatabaseFailure, type DatabaseReason, type DatabaseStep,
  type MigrateError, DatabaseFault, InTransaction, MigrateError, MigrationFailed,
  MigrationNotRecorded, NoTransaction, ReadingApplied, ReadingHistory,
  UpgradingTables, WritingHistory,
}
import dream_migrate/error/messages.{
  database_step_error, migrate_error_to_error, shared_timestamps_error,
}
import dream_migrate/migration/folder.{type Migration, read_folder}
import dream_migrate/migration/plan.{plan_up}
import dream_migrate/report.{
  type Outcome, type Ran, type Report, Applied, Failed, Ran, Report, RolledBack,
  Running, Up,
}
import dream_migrate/settings.{type Settings}
import gleam/list.{try_map}
import gleam/option.{type Option, None, Some}
import gleam/result.{map_error, replace, try}

/// The database and the locked connection of a run.
pub type Session(connection) {
  Session(database: Database(connection), connection: connection)
}

/// Applies every pending migration, in order. The run stops at the first
/// migration that fails.
pub fn apply_on(
  session: Session(connection),
  settings: Settings,
) -> Result(Report, Error(MigrateError)) {
  let Session(database:, connection:) = session
  use Nil <- try(
    database.upgrade_tables(connection)
    |> map_error(upgrade_error),
  )
  use folder <- try(read_folder(settings))
  use applied <- try(
    database.read_applied(connection) |> map_error(step_error(ReadingApplied)),
  )
  use history <- try(
    database.read_history(connection) |> map_error(step_error(ReadingHistory)),
  )
  use up_plan <- try(plan_up(folder, applied, history, settings))
  use ran <- try(try_map(up_plan.pending, apply_migration(session, _)))
  Ok(Report(ran:))
}

fn upgrade_error(failure: UpgradeFailure) -> Error(MigrateError) {
  case failure {
    SharedTimestamps(rows) -> shared_timestamps_error(rows)
    UpgradeFailed(failure) -> database_step_error(UpgradingTables, failure)
  }
}

fn step_error(
  step: DatabaseStep,
) -> fn(DatabaseFailure) -> Error(MigrateError) {
  database_step_error(step, _)
}

fn apply_migration(
  session: Session(connection),
  migration: Migration,
) -> Result(Ran, Error(MigrateError)) {
  use id <- try(
    session.database.start_run(session.connection, up_run(migration))
    |> map_error(step_error(WritingHistory)),
  )
  case migration.transaction {
    InTransaction -> apply_in_transaction(session, migration, id)
    NoTransaction -> apply_without_transaction(session, migration, id)
  }
}

fn apply_in_transaction(
  session: Session(connection),
  migration: Migration,
  id: Int,
) -> Result(Ran, Error(MigrateError)) {
  let step = up_step(migration, id)
  case session.database.run_in_transaction(session.connection, step) {
    Ok(Nil) -> close_applied(session, migration, id)
    Error(failure) ->
      close_failed(
        session,
        #(id, RolledBack, failure),
        failed_error(migration, MigrationFailed(InTransaction, failure)),
      )
  }
}

fn apply_without_transaction(
  session: Session(connection),
  migration: Migration,
  id: Int,
) -> Result(Ran, Error(MigrateError)) {
  let step = up_step(migration, id)
  case session.database.run_without_transaction(session.connection, step) {
    Ok(Nil) -> Ok(applied_ran(migration))
    Error(step_failure) ->
      close_step_failure(session, migration, #(id, step_failure))
  }
}

fn close_step_failure(
  session: Session(connection),
  migration: Migration,
  failed_step: #(Int, StepFailure),
) -> Result(Ran, Error(MigrateError)) {
  case failed_step {
    #(id, SectionFailed(failure)) ->
      close_failed(
        session,
        #(id, Failed, failure),
        failed_error(migration, MigrationFailed(NoTransaction, failure)),
      )
    #(id, BookkeepingFailed(failure)) ->
      close_failed(
        session,
        #(id, Failed, failure),
        failed_error(migration, MigrationNotRecorded(failure)),
      )
  }
}

fn close_applied(
  session: Session(connection),
  migration: Migration,
  id: Int,
) -> Result(Ran, Error(MigrateError)) {
  close_run(session, id, Applied, None)
  |> replace(applied_ran(migration))
}

fn applied_ran(migration: Migration) -> Ran {
  Ran(migration: migration.name_with_timestamp, action: Up, outcome: Applied)
}

/// Closes the row with the outcome and the failure, then gives the error
/// of the migration.
fn close_failed(
  session: Session(connection),
  closing: #(Int, Outcome, DatabaseFailure),
  error: Error(MigrateError),
) -> Result(Ran, Error(MigrateError)) {
  let #(id, outcome, failure) = closing
  use Nil <- try(close_run(session, id, outcome, Some(failure)))
  Error(error)
}

fn close_run(
  session: Session(connection),
  id: Int,
  outcome: Outcome,
  failure: Option(DatabaseFailure),
) -> Result(Nil, Error(MigrateError)) {
  let end = RunEnd(id:, outcome:, failure:, settled_by_next_run: False)
  session.database.finish_run(session.connection, end)
  |> map_error(step_error(WritingHistory))
}

fn failed_error(
  migration: Migration,
  reason: DatabaseReason,
) -> Error(MigrateError) {
  migrate_error_to_error(MigrateError(
    path: Some(migration.path),
    reason: DatabaseFault(reason),
  ))
}

fn up_run(migration: Migration) -> NewRun {
  NewRun(
    action: Up,
    migration: Some(migration.name_with_timestamp),
    sha256: Some(migration.sha256),
    outcome: Running,
    reason: None,
    repairs: None,
    out_of_order: False,
    newest_applied: None,
    accepted_changed_file: False,
  )
}

fn up_step(migration: Migration, history_id: Int) -> Step {
  Step(
    history_id:,
    sql: migration.up,
    bookkeeping: InsertApplied(
      name: migration.name,
      sha256: migration.sha256,
      created_at: migration.created_at,
    ),
  )
}
