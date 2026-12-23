//// One run of up on a locked connection: upgrade the tables, read the
//// folder with the database, plan, then apply each pending migration. It
//// also runs one attempt of a migration, by the path of its file.

import dream_errors.{type Error}
import dream_migrate/database.{
  type AppliedMigration, type Bookkeeping, type Database, type HistoryRow,
  type LockRow, type NewRun, type Step, type StepFailure, type UpgradeFailure,
  BookkeepingFailed, InsertApplied, NewRun, NoBookkeeping, RunEnd, SectionFailed,
  SharedTimestamps, Step, UpgradeFailed,
}
import dream_migrate/error.{
  type DatabaseFailure, type DatabaseReason, type MigrateError, type Transaction,
  DatabaseFault, InTransaction, MigrateError, MigrationFailed,
  MigrationNotRecorded, NoTransaction, ReadingApplied, ReadingHistory,
  UpgradingTables, WritingHistory,
}
import dream_migrate/internal/error/messages.{
  database_step_error, migrate_error_to_error, shared_timestamps_error,
}
import dream_migrate/internal/migration/folder.{
  type Folder, type Migration, type Repeatable, load_folder,
}
import dream_migrate/internal/migration/plan.{
  type UpPlan, build_up_plan, find_newest_applied_name,
  get_repeatable_history_name,
}
import dream_migrate/internal/migration/rows.{is_running}
import dream_migrate/internal/migration/settle.{get_settled_outcome}
import dream_migrate/report.{
  type Action, type LockChange, type Outcome, type Ran, type Report, Applied,
  Failed, LockChange, Ran, Report, RolledBack, Running, Up,
}
import dream_migrate/settings.{type Settings}
import gleam/list.{append, contains, filter, try_each, try_map}
import gleam/option.{type Option, None, Some, is_some}
import gleam/result.{map, map_error, replace, try}

/// The database and the locked connection of a run.
pub type Session(connection) {
  Session(database: Database(connection), connection: connection)
}

/// The folder and the records of the database that a run plans from.
pub type RunState {
  RunState(
    folder: Folder,
    applied: List(AppliedMigration),
    history: List(HistoryRow),
  )
}

/// One migration or repeatable file to run: its path, its name in the
/// history, the action of its history row, its hash, its SQL and its
/// bookkeeping.
pub type Attempt {
  Attempt(
    path: String,
    name: String,
    action: Action,
    sha256: String,
    sql: String,
    bookkeeping: Bookkeeping,
    /// The newest applied migration, when this one runs out of order.
    out_of_order_after: Option(String),
    /// Whether down runs a file that changed after it was applied.
    accepted_changed_file: Bool,
  )
}

/// The pending migrations that run out of order, and the newest applied
/// migration that they run after.
type Order {
  Order(out_of_order: List(Migration), newest_applied: Option(String))
}

/// Applies every pending migration, in order. The run stops at the first
/// migration that fails.
pub fn apply_on(
  settings: Settings,
  database: Database(connection),
  connection: connection,
) -> Result(Report, Error(MigrateError)) {
  let session = Session(database:, connection:)
  use state <- try(init_run(session, settings))
  use up_plan <- try(build_up_plan(
    state.folder,
    state.applied,
    state.history,
    settings,
  ))
  use migrations_ran <- try(
    try_map(up_plan.pending, apply_migration(
      session,
      _,
      get_order(up_plan, state.applied),
    )),
  )
  use repeatables_ran <- try(
    try_map(up_plan.repeatables, apply_repeatable(session, _)),
  )
  Ok(Report(ran: append(migrations_ran, repeatables_ran), down_lock: None))
}

/// Writes a closed lock or unlock row, with `reason`. It gives who wrote
/// it and when, as the database recorded them.
pub fn save_lock_row(
  session: Session(connection),
  action: Action,
  reason: Option(String),
) -> Result(LockChange, Error(MigrateError)) {
  session.database.write_lock_row(action, reason, session.connection)
  |> map_error(database_step_error(WritingHistory, _))
  |> map(lock_change(_, action, reason))
}

/// Upgrades the tables, reads the folder with the database, then closes
/// each row that a crashed run left running.
pub fn init_run(
  session: Session(connection),
  settings: Settings,
) -> Result(RunState, Error(MigrateError)) {
  let Session(database:, connection:) = session
  use Nil <- try(upgrade(session))
  use folder <- try(load_folder(settings))
  use applied <- try(
    database.read_applied(connection)
    |> map_error(database_step_error(ReadingApplied, _)),
  )
  use unsettled_history <- try(load_history(session))
  use Nil <- try(
    filter(unsettled_history, is_running)
    |> try_each(handle_pending_row(session, _, #(folder, applied))),
  )
  use history <- try(load_history(session))
  Ok(RunState(folder:, applied:, history:))
}

/// Makes or upgrades the tables of Dream Migrate.
pub fn upgrade(
  session: Session(connection),
) -> Result(Nil, Error(MigrateError)) {
  session.database.upgrade_tables(session.connection)
  |> map_error(upgrade_error)
}

/// The history, or the error of a failed read.
pub fn load_history(
  session: Session(connection),
) -> Result(List(HistoryRow), Error(MigrateError)) {
  session.database.read_history(session.connection)
  |> map_error(database_step_error(ReadingHistory, _))
}

/// Starts the running history row of an attempt, then runs its SQL inside
/// or outside a transaction, and closes the row.
pub fn apply_attempt(
  session: Session(connection),
  attempt: Attempt,
  transaction: Transaction,
) -> Result(Ran, Error(MigrateError)) {
  use id <- try(
    session.database.start_run(attempt_run(attempt), session.connection)
    |> map_error(database_step_error(WritingHistory, _)),
  )
  case transaction {
    InTransaction -> apply_in_transaction(session, attempt, id)
    NoTransaction -> apply_without_transaction(session, attempt, id)
  }
}

fn lock_change(
  lock_row: LockRow,
  action: Action,
  reason: Option(String),
) -> LockChange {
  LockChange(action:, by: lock_row.done_by, at: lock_row.started_at, reason:)
}

fn upgrade_error(failure: UpgradeFailure) -> Error(MigrateError) {
  case failure {
    SharedTimestamps(rows) -> shared_timestamps_error(rows)
    UpgradeFailed(failure) -> database_step_error(UpgradingTables, failure)
  }
}

/// Closes a row that a crashed run left running, as the next run.
fn handle_pending_row(
  session: Session(connection),
  row: HistoryRow,
  state: #(Folder, List(AppliedMigration)),
) -> Result(Nil, Error(MigrateError)) {
  let #(folder, applied) = state
  let end =
    RunEnd(
      id: row.id,
      outcome: get_settled_outcome(row, folder, applied),
      failure: None,
      settled_by_next_run: True,
    )
  session.database.finish_run(end, session.connection)
  |> map_error(database_step_error(WritingHistory, _))
}

fn get_order(up_plan: UpPlan, applied: List(AppliedMigration)) -> Order {
  Order(
    out_of_order: up_plan.out_of_order,
    newest_applied: find_newest_applied_name(applied),
  )
}

fn find_order_conflict(migration: Migration, order: Order) -> Option(String) {
  case contains(order.out_of_order, migration) {
    True -> order.newest_applied
    False -> None
  }
}

fn apply_migration(
  session: Session(connection),
  migration: Migration,
  order: Order,
) -> Result(Ran, Error(MigrateError)) {
  migration_attempt(migration, find_order_conflict(migration, order))
  |> apply_attempt(session, _, migration.transaction)
}

/// Applies a repeatable file, always in its own transaction.
fn apply_repeatable(
  session: Session(connection),
  repeatable: Repeatable,
) -> Result(Ran, Error(MigrateError)) {
  apply_attempt(session, repeatable_attempt(repeatable), InTransaction)
}

fn apply_in_transaction(
  session: Session(connection),
  attempt: Attempt,
  id: Int,
) -> Result(Ran, Error(MigrateError)) {
  let step = attempt_step(attempt, id)
  case session.database.run_in_transaction(step, session.connection) {
    Ok(Nil) -> handle_applied_step(session, attempt, id)
    Error(failure) ->
      handle_failed_step(
        session,
        #(id, RolledBack, failure),
        failed_error(attempt, MigrationFailed(InTransaction, failure)),
      )
  }
}

fn apply_without_transaction(
  session: Session(connection),
  attempt: Attempt,
  id: Int,
) -> Result(Ran, Error(MigrateError)) {
  let step = attempt_step(attempt, id)
  case session.database.run_without_transaction(step, session.connection) {
    Ok(Nil) -> Ok(applied_ran(attempt))
    Error(step_failure) ->
      handle_step_failure(session, attempt, #(id, step_failure))
  }
}

fn handle_step_failure(
  session: Session(connection),
  attempt: Attempt,
  failed_step: #(Int, StepFailure),
) -> Result(Ran, Error(MigrateError)) {
  case failed_step {
    #(id, SectionFailed(failure)) ->
      handle_failed_step(
        session,
        #(id, get_section_outcome(failure), failure),
        failed_error(attempt, MigrationFailed(NoTransaction, failure)),
      )
    #(id, BookkeepingFailed(failure)) ->
      handle_failed_step(
        session,
        #(id, Failed, failure),
        failed_error(attempt, MigrationNotRecorded(failure)),
      )
  }
}

/// A statement outside a transaction that fails with SQLSTATE 25001
/// never ran: PostgreSQL rolled back the whole message. Any other failure
/// may leave the database half changed.
fn get_section_outcome(failure: DatabaseFailure) -> Outcome {
  case failure.sql_state {
    Some("25001") -> RolledBack
    _ -> Failed
  }
}

fn handle_applied_step(
  session: Session(connection),
  attempt: Attempt,
  id: Int,
) -> Result(Ran, Error(MigrateError)) {
  stop_run(session, id, Applied, None)
  |> replace(applied_ran(attempt))
}

fn applied_ran(attempt: Attempt) -> Ran {
  Ran(migration: attempt.name, action: attempt.action, outcome: Applied)
}

/// Closes the row with the outcome and the failure, then gives the error
/// of the migration.
fn handle_failed_step(
  session: Session(connection),
  closing: #(Int, Outcome, DatabaseFailure),
  error: Error(MigrateError),
) -> Result(Ran, Error(MigrateError)) {
  let #(id, outcome, failure) = closing
  use Nil <- try(stop_run(session, id, outcome, Some(failure)))
  Error(error)
}

fn stop_run(
  session: Session(connection),
  id: Int,
  outcome: Outcome,
  failure: Option(DatabaseFailure),
) -> Result(Nil, Error(MigrateError)) {
  let end = RunEnd(id:, outcome:, failure:, settled_by_next_run: False)
  session.database.finish_run(end, session.connection)
  |> map_error(database_step_error(WritingHistory, _))
}

fn failed_error(
  attempt: Attempt,
  reason: DatabaseReason,
) -> Error(MigrateError) {
  migrate_error_to_error(MigrateError(
    path: Some(attempt.path),
    reason: DatabaseFault(reason),
  ))
}

fn attempt_run(attempt: Attempt) -> NewRun {
  NewRun(
    action: attempt.action,
    migration: Some(attempt.name),
    sha256: Some(attempt.sha256),
    outcome: Running,
    reason: None,
    repairs: None,
    out_of_order: is_some(attempt.out_of_order_after),
    newest_applied: attempt.out_of_order_after,
    accepted_changed_file: attempt.accepted_changed_file,
  )
}

fn attempt_step(attempt: Attempt, history_id: Int) -> Step {
  Step(sql: attempt.sql, bookkeeping: attempt.bookkeeping, history_id:)
}

fn migration_attempt(
  migration: Migration,
  out_of_order_after: Option(String),
) -> Attempt {
  Attempt(
    path: migration.path,
    name: migration.name_with_timestamp,
    action: Up,
    sha256: migration.sha256,
    sql: migration.up,
    bookkeeping: InsertApplied(
      name: migration.name,
      sha256: migration.sha256,
      created_at: migration.created_at,
    ),
    out_of_order_after:,
    accepted_changed_file: False,
  )
}

fn repeatable_attempt(repeatable: Repeatable) -> Attempt {
  Attempt(
    path: repeatable.path,
    name: get_repeatable_history_name(repeatable),
    action: Up,
    sha256: repeatable.sha256,
    sql: repeatable.up,
    bookkeeping: NoBookkeeping,
    out_of_order_after: None,
    accepted_changed_file: False,
  )
}
