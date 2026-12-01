//// The plan of a run: what to apply or revert, and what to refuse. The plan is a
//// pure function of the migration folder, the applied migrations, the
//// history and the settings. It reads no database.

import dream_errors.{type Error}
import dream_migrate/database.{
  type AppliedMigration, type HistoryRow, HistoryRow,
}
import dream_migrate/error.{
  type MigrateError, AppliedFileMissing, BlockedByFailedRun, ChangedAfterApplied,
  DownLocked, FileFault, MigrateError, MissingDownSection, OutOfOrder, PlanFault,
}
import dream_migrate/internal/error/messages.{migrate_error_to_error}
import dream_migrate/internal/migration/folder.{
  type Folder, type Migration, type Repeatable,
}
import dream_migrate/report.{
  Applied, Down, Failed, LockDown, Repair, Running, UnlockDown, Up,
}
import dream_migrate/settings.{type Settings}
import gleam/int.{to_string}
import gleam/list.{any, filter, find, last, map, max, try_each}
import gleam/option.{type Option, None, Some, from_result, map as map_option}
import gleam/order.{type Order, Lt}
import gleam/result.{is_ok, map_error, replace_error, try}
import gleam/string.{concat, pad_start}
import gleam/time/calendar.{month_to_int, utc_offset}
import gleam/time/timestamp.{type Timestamp, compare, to_calendar}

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
  use Nil <- try(
    try_each(applied, check_file_present(_, folder.migrations, settings.folder)),
  )
  let pending = filter(folder.migrations, is_pending(_, applied))
  use out_of_order <- try(check_order(pending, applied, settings))
  Ok(UpPlan(
    pending:,
    out_of_order:,
    repeatables: filter(folder.repeatables, needs_run(_, history)),
    crashed_runs: filter(history, is_running),
  ))
}

/// What a run of down reverts.
pub type DownPlan {
  /// No migration is applied, so there is nothing to revert.
  NothingToRevert
  /// Revert `migration` with `down`, the SQL of its down section.
  /// `accepted_changed_file` says that the file changed after it was
  /// applied, and the settings accept that.
  RevertMigration(
    migration: Migration,
    down: String,
    accepted_changed_file: Bool,
  )
}

/// The plan of down: the newest applied migration. It refuses to run
/// while a failed migration is not repaired, or while down is locked
/// unless the settings allow it. It also refuses when the file of that
/// migration is missing, when it changed while the settings do not accept
/// changed files, or when the file has no down section.
pub fn plan_down(
  folder: Folder,
  applied: List(AppliedMigration),
  history: List(HistoryRow),
  settings: Settings,
) -> Result(DownPlan, Error(MigrateError)) {
  checked_plan_down(folder, applied, history, settings)
  |> map_error(migrate_error_to_error)
}

fn checked_plan_down(
  folder: Folder,
  applied: List(AppliedMigration),
  history: List(HistoryRow),
  settings: Settings,
) -> Result(DownPlan, MigrateError) {
  use Nil <- try(refuse_blocking_failure(history))
  use Nil <- try(refuse_locked_down(history, settings))
  case max(applied, by_created_at) {
    Ok(newest) -> plan_revert(newest, folder, settings)
    Error(Nil) -> Ok(NothingToRevert)
  }
}

fn plan_revert(
  newest: AppliedMigration,
  folder: Folder,
  settings: Settings,
) -> Result(DownPlan, MigrateError) {
  use migration <- try(
    find(folder.migrations, is_file_of(_, newest))
    |> replace_error(file_missing(newest, settings.folder)),
  )
  use accepted_changed_file <- try(check_down_hash(migration, newest, settings))
  down_section(migration, accepted_changed_file)
}

/// Whether down accepts a changed file: `False` for an unchanged file.
fn check_down_hash(
  migration: Migration,
  row: AppliedMigration,
  settings: Settings,
) -> Result(Bool, MigrateError) {
  case row.sha256 == migration.sha256, settings.accept_changed_files {
    True, _ -> Ok(False)
    False, True -> Ok(True)
    False, False -> Error(changed_after_applied(migration, row))
  }
}

fn down_section(
  migration: Migration,
  accepted_changed_file: Bool,
) -> Result(DownPlan, MigrateError) {
  case migration.down {
    Some(down) -> Ok(RevertMigration(migration:, down:, accepted_changed_file:))
    None ->
      Error(MigrateError(
        path: Some(migration.path),
        reason: FileFault(MissingDownSection),
      ))
  }
}

/// Whether down is locked: the latest lock or unlock row is a lock.
pub fn is_down_locked(history: List(HistoryRow)) -> Bool {
  is_ok(locking_row(history))
}

/// The row that locks down: the latest lock or unlock row, when it is a
/// lock.
fn locking_row(history: List(HistoryRow)) -> Result(HistoryRow, Nil) {
  case last_lock_change(history) {
    Ok(HistoryRow(action: LockDown, ..) as row) -> Ok(row)
    _ -> Error(Nil)
  }
}

fn refuse_locked_down(
  history: List(HistoryRow),
  settings: Settings,
) -> Result(Nil, MigrateError) {
  case locking_row(history), settings.allow_locked_down {
    Ok(row), False ->
      Error(MigrateError(
        path: None,
        reason: PlanFault(DownLocked(
          locked_by: row.done_by,
          locked_at: row.started_at,
          locked_reason: row.reason,
        )),
      ))
    _, _ -> Ok(Nil)
  }
}

fn is_lock_or_unlock(row: HistoryRow) -> Bool {
  row.action == LockDown || row.action == UnlockDown
}

/// The failed up and down rows that no repair row points at. Each one
/// blocks every run.
pub fn unrepaired_failures(history: List(HistoryRow)) -> List(HistoryRow) {
  filter(history, is_unrepaired_failure(_, history))
}

/// The latest lock or unlock row, if there is one.
pub fn last_lock_change(history: List(HistoryRow)) -> Result(HistoryRow, Nil) {
  last(filter(history, is_lock_or_unlock))
}

/// Whether a migration that is not applied is older than the newest
/// applied migration.
pub fn is_out_of_order(
  migration: Migration,
  applied: List(AppliedMigration),
) -> Bool {
  case max(applied, by_created_at) {
    Ok(newest) -> is_older(migration, newest)
    Error(Nil) -> False
  }
}

fn refuse_blocking_failure(
  history: List(HistoryRow),
) -> Result(Nil, MigrateError) {
  case unrepaired_failures(history) {
    [HistoryRow(id:, migration: Some(migration), ..), ..] ->
      Error(MigrateError(
        path: None,
        reason: PlanFault(BlockedByFailedRun(history_id: id, migration:)),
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
      Error(changed_after_applied(migration, row))
    _ -> Ok(Nil)
  }
}

fn changed_after_applied(
  migration: Migration,
  row: AppliedMigration,
) -> MigrateError {
  MigrateError(
    path: Some(migration.path),
    reason: PlanFault(ChangedAfterApplied(
      applied_sha256: row.sha256,
      file_sha256: migration.sha256,
    )),
  )
}

fn check_file_present(
  row: AppliedMigration,
  migrations: List(Migration),
  folder: String,
) -> Result(Nil, MigrateError) {
  case any(migrations, is_file_of(_, row)) {
    True -> Ok(Nil)
    False -> Error(file_missing(row, folder))
  }
}

fn is_file_of(migration: Migration, row: AppliedMigration) -> Bool {
  migration.created_at == row.created_at
}

/// The name of the newest applied migration in the history, for example
/// `20260102090000-add_widget_color`. `None` when nothing is applied.
pub fn newest_applied_name(applied: List(AppliedMigration)) -> Option(String) {
  max(applied, by_created_at)
  |> from_result
  |> map_option(applied_name)
}

/// The name of an applied migration in the history, for example
/// `20260101090000-create_widgets`.
pub fn applied_name(row: AppliedMigration) -> String {
  timestamp_digits(row.created_at) <> "-" <> row.name
}

fn file_missing(row: AppliedMigration, folder: String) -> MigrateError {
  let name_with_timestamp = applied_name(row)
  MigrateError(
    path: Some(folder <> "/" <> name_with_timestamp <> ".sql"),
    reason: PlanFault(AppliedFileMissing(
      migration: name_with_timestamp,
      folder:,
    )),
  )
}

/// `YYYYMMDDHHMMSS` of a timestamp, in UTC, as in a file name.
pub fn timestamp_digits(created_at: Timestamp) -> String {
  let #(date, time) = to_calendar(created_at, utc_offset)
  [
    #(date.year, 4),
    #(month_to_int(date.month), 2),
    #(date.day, 2),
    #(time.hours, 2),
    #(time.minutes, 2),
    #(time.seconds, 2),
  ]
  |> map(padded_digits)
  |> concat
}

fn padded_digits(part: #(Int, Int)) -> String {
  pad_start(to_string(part.0), part.1, "0")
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
        reason: PlanFault(OutOfOrder(newest_applied: applied_name(newest))),
      ))
    _, _ -> Ok(out_of_order)
  }
}

/// Whether a repeatable file is new or changed since it was last applied.
fn needs_run(repeatable: Repeatable, history: List(HistoryRow)) -> Bool {
  case last_applied_run(repeatable, history) {
    Ok(row) -> row.sha256 != Some(repeatable.sha256)
    Error(Nil) -> True
  }
}

/// The newest up row that applied a repeatable file, if there is one.
pub fn last_applied_run(
  repeatable: Repeatable,
  history: List(HistoryRow),
) -> Result(HistoryRow, Nil) {
  last(filter(history, is_applied_run_of(_, repeatable)))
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
