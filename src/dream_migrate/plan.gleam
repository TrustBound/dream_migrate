//// The plan of a run: what to apply, and what to refuse. The plan is a
//// pure function of the migration folder, the applied migrations, the
//// history and the settings. It reads no database.

import dream_errors.{type Error}
import dream_migrate/database.{
  type AppliedMigration, type HistoryRow, Applied, Down, Failed, HistoryRow,
  LockDown, Repair, Running, UnlockDown, Up,
}
import dream_migrate/error.{
  type MigrateError, BlockedByFailedRun, ChangedAfterApplied, MigrateError,
  OutOfOrder,
}
import dream_migrate/error/messages.{migrate_error_to_error}
import dream_migrate/folder.{type Folder, type Migration, type Repeatable}
import dream_migrate/settings.{type Settings}
import gleam/list.{any, filter, find, last, max, try_each}
import gleam/option.{None, Some}
import gleam/order.{type Order, Lt}
import gleam/result.{map_error, try}
import gleam/time/timestamp.{type Timestamp, compare}

/// What a run of up applies.
pub type UpPlan {
  UpPlan(
    /// The migrations that are not applied, in timestamp order.
    pending: List(Migration),
    /// The pending migrations that are older than the newest applied
    /// migration. Only allowed out of order.
    out_of_order: List(Migration),
    /// The repeatable files that are new or changed, in number order.
    repeatables: List(Repeatable),
    /// The history rows that a crashed run left running, for this run to
    /// settle.
    crashed_runs: List(HistoryRow),
  )
}

/// The plan of up. It refuses to run while a failed migration is not
/// repaired, when the file of an applied migration changed, and, unless
/// the settings allow it, when a pending migration is out of order.
pub fn plan_up(
  folder: Folder,
  applied: List(AppliedMigration),
  history: List(HistoryRow),
  settings: Settings,
) -> Result(UpPlan, Error(MigrateError)) {
  checked_plan_up(folder, applied, history, settings)
  |> map_error(migrate_error_to_error)
}

fn checked_plan_up(
  folder: Folder,
  applied: List(AppliedMigration),
  history: List(HistoryRow),
  settings: Settings,
) -> Result(UpPlan, MigrateError) {
  use Nil <- try(refuse_blocking_failure(history))
  use Nil <- try(try_each(folder.migrations, check_hash(_, applied)))
  let pending = filter(folder.migrations, is_pending(_, applied))
  use out_of_order <- try(check_order(pending, applied, settings))
  Ok(UpPlan(
    pending:,
    out_of_order:,
    repeatables: filter(folder.repeatables, needs_run(_, history)),
    crashed_runs: filter(history, is_running),
  ))
}

/// Whether down is locked: the latest lock or unlock row is a lock.
pub fn is_down_locked(history: List(HistoryRow)) -> Bool {
  case last(filter(history, is_lock_or_unlock)) {
    Ok(HistoryRow(action: LockDown, ..)) -> True
    _ -> False
  }
}

fn is_lock_or_unlock(row: HistoryRow) -> Bool {
  row.action == LockDown || row.action == UnlockDown
}

fn refuse_blocking_failure(
  history: List(HistoryRow),
) -> Result(Nil, MigrateError) {
  case filter(history, is_unrepaired_failure(_, history)) {
    [HistoryRow(id:, migration: Some(migration), ..), ..] ->
      Error(MigrateError(
        path: None,
        reason: BlockedByFailedRun(history_id: id, migration:),
      ))
    _ -> Ok(Nil)
  }
}

fn is_unrepaired_failure(row: HistoryRow, history: List(HistoryRow)) -> Bool {
  is_failed_migration(row) && !any(history, repairs(_, row.id))
}

fn is_failed_migration(row: HistoryRow) -> Bool {
  row.outcome == Failed && { row.action == Up || row.action == Down }
}

fn repairs(row: HistoryRow, failed_id: Int) -> Bool {
  row.action == Repair && row.repairs == Some(failed_id)
}

fn check_hash(
  migration: Migration,
  applied: List(AppliedMigration),
) -> Result(Nil, MigrateError) {
  case find(applied, has_created_at(_, migration.created_at)) {
    Ok(row) if row.sha256 != migration.sha256 ->
      Error(MigrateError(
        path: Some(migration.path),
        reason: ChangedAfterApplied(
          applied_sha256: row.sha256,
          file_sha256: migration.sha256,
        ),
      ))
    _ -> Ok(Nil)
  }
}

fn has_created_at(row: AppliedMigration, created_at: Timestamp) -> Bool {
  row.created_at == created_at
}

fn is_pending(migration: Migration, applied: List(AppliedMigration)) -> Bool {
  !any(applied, has_created_at(_, migration.created_at))
}

fn check_order(
  pending: List(Migration),
  applied: List(AppliedMigration),
  settings: Settings,
) -> Result(List(Migration), MigrateError) {
  case max(applied, by_created_at) {
    Ok(newest) ->
      check_order_against(
        filter(pending, is_older(_, newest)),
        newest,
        settings,
      )
    Error(Nil) -> Ok([])
  }
}

fn by_created_at(one: AppliedMigration, other: AppliedMigration) -> Order {
  compare(one.created_at, other.created_at)
}

fn is_older(migration: Migration, newest: AppliedMigration) -> Bool {
  compare(migration.created_at, newest.created_at) == Lt
}

fn check_order_against(
  out_of_order: List(Migration),
  newest: AppliedMigration,
  settings: Settings,
) -> Result(List(Migration), MigrateError) {
  case out_of_order, settings.allow_out_of_order {
    [first, ..], False ->
      Error(MigrateError(
        path: Some(first.path),
        reason: OutOfOrder(newest_applied: newest.name),
      ))
    _, _ -> Ok(out_of_order)
  }
}

/// Whether a repeatable file is new or changed since it was last applied.
fn needs_run(repeatable: Repeatable, history: List(HistoryRow)) -> Bool {
  case last(filter(history, is_applied_run_of(_, repeatable))) {
    Ok(row) -> row.sha256 != Some(repeatable.sha256)
    Error(Nil) -> True
  }
}

fn is_applied_run_of(row: HistoryRow, repeatable: Repeatable) -> Bool {
  row.action == Up
  && row.outcome == Applied
  && row.migration == Some(repeatable_history_name(repeatable))
}

/// The name of a repeatable file in the history, for example
/// `repeatable/1_widget_kinds`.
pub fn repeatable_history_name(repeatable: Repeatable) -> String {
  "repeatable/" <> repeatable.name
}

fn is_running(row: HistoryRow) -> Bool {
  row.outcome == Running
}
