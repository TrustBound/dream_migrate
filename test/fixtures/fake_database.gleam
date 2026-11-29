//// A database with no server: its checked read gives fixed applied
//// migrations and history rows, and every other function refuses. A
//// status reads only through the checked read.

import dream_errors.{type Error}
import dream_migrate/database.{
  type AppliedMigration, type Database, type HistoryRow, type LockRow,
  type LockedConnectionFailure, type NewRun, type RunEnd, type Step,
  type StepFailure, type UpgradeFailure, CheckedFacts, ConnectFailed, Database,
  SectionFailed, UpgradeFailed,
}
import dream_migrate/error.{type DatabaseFailure, type MigrateError}
import dream_migrate/report.{type Action, type Report}
import dream_migrate/settings.{type Settings}
import fixtures/plan_inputs.{division_by_zero}
import gleam/option.{type Option}

/// The database whose checked read gives `applied` and `history`.
pub fn fake_database(
  applied: List(AppliedMigration),
  history: List(HistoryRow),
) -> Database(Nil) {
  Database(
    with_locked_connection: refuse_locked_connection,
    read_checked: fn(_settings) {
      Ok(Ok(CheckedFacts(applied: applied, history: history)))
    },
    upgrade_tables: refuse_upgrade,
    read_applied: refuse_read,
    read_history: refuse_read,
    start_run: refuse_start,
    write_lock_row: refuse_lock_row,
    finish_run: refuse_finish,
    run_in_transaction: refuse_step,
    run_without_transaction: refuse_step_outside,
  )
}

fn refuse_locked_connection(
  _settings: Settings,
  _next: fn(Nil) -> Result(Report, Error(MigrateError)),
) -> Result(Result(Report, Error(MigrateError)), LockedConnectionFailure) {
  Error(ConnectFailed(division_by_zero()))
}

fn refuse_upgrade(_connection: Nil) -> Result(Nil, UpgradeFailure) {
  Error(UpgradeFailed(division_by_zero()))
}

fn refuse_read(_connection: Nil) -> Result(a, DatabaseFailure) {
  Error(division_by_zero())
}

fn refuse_start(
  _connection: Nil,
  _run: NewRun,
) -> Result(Int, DatabaseFailure) {
  Error(division_by_zero())
}

fn refuse_lock_row(
  _connection: Nil,
  _action: Action,
  _reason: Option(String),
) -> Result(LockRow, DatabaseFailure) {
  Error(division_by_zero())
}

fn refuse_finish(
  _connection: Nil,
  _end: RunEnd,
) -> Result(Nil, DatabaseFailure) {
  Error(division_by_zero())
}

fn refuse_step(_connection: Nil, _step: Step) -> Result(Nil, DatabaseFailure) {
  Error(division_by_zero())
}

fn refuse_step_outside(
  _connection: Nil,
  _step: Step,
) -> Result(Nil, StepFailure) {
  Error(SectionFailed(division_by_zero()))
}
