//// The status of the migrations: the state of each migration or
//// repeatable file, in the order that they run, the failed migration that
//// blocks runs, and the down lock. A status only reads.
////
//// ### Show the status of the migrations of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/status_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
////
//// ```gleam
//// import dream_errors.{type Error}
//// import dream_migrate/error.{type MigrateError}
//// import dream_migrate/postgres.{postgres}
//// import dream_migrate/settings.{folder, settings}
//// import dream_migrate/status.{type Status, get_status}
//// import dream_postgres/config.{type Config}
////
//// /// The status of the migrations of the folder `migrations` on the
//// /// database of `config`. It changes nothing.
//// pub fn status(
////   config: Config,
////   migrations: String,
//// ) -> Result(Status, Error(MigrateError)) {
////   get_status(postgres(config), settings() |> folder(migrations))
//// }
//// ```

import dream_errors.{type Error}
import dream_migrate/database.{
  type AppliedMigration, type Database, type HistoryRow, HistoryRow,
}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/migration/folder.{
  type Folder, type Migration, type Repeatable, load_folder,
}
import dream_migrate/internal/migration/plan.{
  find_last_applied_run, find_last_lock_change, get_applied_name,
  get_repeatable_history_name, get_unrepaired_failures, is_out_of_order,
}
import dream_migrate/internal/migration/rows.{has_no_file, is_file_of}
import dream_migrate/internal/migration/validate.{load_checked_facts}
import dream_migrate/report.{LockDown, Up}
import dream_migrate/settings.{type Settings}
import gleam/list.{
  any, append, filter, filter_map, find, first, last, map, sort, unique,
}
import gleam/option.{
  type Option, None, Some, from_result, is_some, map as map_option, then,
}
import gleam/order.{type Order}
import gleam/result.{try}
import gleam/string.{lowercase, starts_with}
import gleam/time/timestamp.{type Timestamp, compare}

/// What a status finds.
pub type Status {
  /// Inspect file and database state before choosing the next command.
  Status(
    /// Every migration, then every repeatable file, in the order that
    /// they run. An applied migration whose file is gone is in its place
    /// by timestamp. Removed repeatable files come last, in the order
    /// that they were first applied.
    migrations: List(Entry),
    /// The failed migration that blocks every run, if there is one.
    blocked_by: Option(String),
    /// The down lock, from the latest lock or unlock row.
    down: DownLock,
  )
}

/// One migration or repeatable file.
pub type Entry {
  /// Describe one file and its current migration state.
  Entry(
    /// The name in the history, for example `20260101090000-create_widgets`
    /// or `repeatable/1_widget_kinds`.
    name: String,
    kind: Kind,
    state: State,
    /// When it was applied: from `_migrations` for a migration, and the
    /// end of its last applied run for a repeatable file.
    applied_at: Option(Timestamp),
    /// Whether down can revert it. `False` for a repeatable file, for a
    /// migration with no down section, and for a missing file.
    can_revert: Bool,
  )
}

/// Whether an entry is a migration or a repeatable file.
pub type Kind {
  /// Track a timestamped file that normally runs once.
  Migration
  /// Run this file again whenever its content changes.
  Repeatable
}

/// The state of an entry.
pub type State {
  /// Applied, and its file is unchanged.
  Applied
  /// The next run applies it. `out_of_order` is `True` for a migration
  /// older than the newest applied one.
  Pending(out_of_order: Bool)
  /// Applied, but its file changed after it was applied. Both hashes are
  /// in lowercase.
  Changed(applied_sha256: String, file_sha256: String)
  /// Its last run failed and is not repaired, so it blocks every run.
  Failed
  /// Applied, but its file is not in the migration folder.
  Missing
  /// A repeatable file that was applied and then deleted. What it wrote
  /// stays in the database.
  Removed
}

/// The down lock, from the latest lock or unlock row.
pub type DownLock {
  /// Down is locked, by the database role `by`.
  Locked(by: String, at: Timestamp, reason: Option(String))
  /// Down was locked, and `by` unlocked it.
  Unlocked(by: String, at: Timestamp, reason: Option(String))
  /// Down was never locked on this database.
  NeverLocked
}

/// Gives the status of the folder of `settings` against the database. It
/// holds the migration lock, reads only, and never upgrades the tables.
///
/// ### Show the status of the migrations of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/status_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/settings.{folder, settings}
/// import dream_migrate/status.{type Status, get_status}
/// import dream_postgres/config.{type Config}
///
/// /// The status of the migrations of the folder `migrations` on the
/// /// database of `config`. It changes nothing.
/// pub fn status(
///   config: Config,
///   migrations: String,
/// ) -> Result(Status, Error(MigrateError)) {
///   get_status(postgres(config), settings() |> folder(migrations))
/// }
/// ```
pub fn get_status(
  database: Database(connection),
  settings: Settings,
) -> Result(Status, Error(MigrateError)) {
  use facts <- try(load_checked_facts(database, settings))
  use folder <- try(load_folder(settings))
  Ok(create_status(folder, facts.applied, facts.history))
}

/// The status of the folder against the applied migrations and the
/// history.
fn create_status(
  folder: Folder,
  applied: List(AppliedMigration),
  history: List(HistoryRow),
) -> Status {
  let failures = get_unrepaired_failures(history)
  Status(
    migrations: append(
      get_migration_entries(folder, applied, failures),
      append(
        map(folder.repeatables, repeatable_entry(_, history)),
        get_removed_entries(folder.repeatables, history),
      ),
    ),
    blocked_by: first(failures) |> from_result |> then(find_row_migration),
    down: get_down_lock(history),
  )
}

fn find_row_migration(row: HistoryRow) -> Option(String) {
  row.migration
}

/// The migration files and the applied migrations with no file, in
/// timestamp order.
fn get_migration_entries(
  folder: Folder,
  applied: List(AppliedMigration),
  failures: List(HistoryRow),
) -> List(Entry) {
  append(
    map(folder.migrations, create_file_entry(_, applied, failures)),
    applied
      |> filter(has_no_file(_, folder.migrations))
      |> map(create_missing_entry),
  )
  |> sort(by_time)
  |> map(create_entry)
}

fn by_time(one: #(Timestamp, Entry), other: #(Timestamp, Entry)) -> Order {
  compare(one.0, other.0)
}

fn create_entry(timed: #(Timestamp, Entry)) -> Entry {
  timed.1
}

fn create_missing_entry(row: AppliedMigration) -> #(Timestamp, Entry) {
  #(
    row.created_at,
    Entry(
      name: get_applied_name(row),
      kind: Migration,
      state: Missing,
      applied_at: Some(row.applied_at),
      can_revert: False,
    ),
  )
}

fn create_file_entry(
  migration: Migration,
  applied: List(AppliedMigration),
  failures: List(HistoryRow),
) -> #(Timestamp, Entry) {
  let row = find(applied, is_file_of(migration, _)) |> from_result
  #(
    migration.created_at,
    Entry(
      name: migration.name_with_timestamp,
      kind: Migration,
      state: get_migration_state(migration, row, #(applied, failures)),
      applied_at: map_option(row, applied_time),
      can_revert: is_some(migration.down),
    ),
  )
}

fn applied_time(row: AppliedMigration) -> Timestamp {
  row.applied_at
}

/// Failed comes first: a failed down leaves its migration applied. Stored
/// hashes are compared in lowercase, as the check does.
fn get_migration_state(
  migration: Migration,
  row: Option(AppliedMigration),
  records: #(List(AppliedMigration), List(HistoryRow)),
) -> State {
  let #(applied, failures) = records
  case any(failures, is_failure_of(_, migration)) {
    True -> Failed
    False -> get_file_state(migration, row, applied)
  }
}

fn is_failure_of(row: HistoryRow, migration: Migration) -> Bool {
  row.migration == Some(migration.name_with_timestamp)
}

fn get_applied_state(migration: Migration, applied_sha256: String) -> State {
  case applied_sha256 == migration.sha256 {
    True -> Applied
    False -> Changed(applied_sha256:, file_sha256: migration.sha256)
  }
}

/// A repeatable file is applied when its last applied run has its hash.
/// Otherwise it is pending, because the next run applies it.
fn repeatable_entry(
  repeatable: Repeatable,
  history: List(HistoryRow),
) -> Entry {
  let last_run = find_last_applied_run(repeatable, history) |> from_result
  Entry(
    name: get_repeatable_history_name(repeatable),
    kind: Repeatable,
    state: get_repeatable_state(repeatable, last_run),
    applied_at: then(last_run, get_finished_time),
    can_revert: False,
  )
}

/// The repeatable files that were applied and are not in the folder now.
fn get_removed_entries(
  repeatables: List(Repeatable),
  history: List(HistoryRow),
) -> List(Entry) {
  history
  |> filter_map(get_applied_repeatable_name)
  |> unique
  |> filter(has_no_repeatable_file(_, repeatables))
  |> map(removed_entry(_, history))
}

/// The name of a repeatable file that an applied up row ran.
fn get_applied_repeatable_name(row: HistoryRow) -> Result(String, Nil) {
  case row {
    HistoryRow(action: Up, outcome: report.Applied, migration: Some(name), ..) ->
      get_repeatable_name(name)
    _ -> Error(Nil)
  }
}

fn get_repeatable_name(name: String) -> Result(String, Nil) {
  case starts_with(name, "repeatable/") {
    True -> Ok(name)
    False -> Error(Nil)
  }
}

fn has_no_repeatable_file(name: String, repeatables: List(Repeatable)) -> Bool {
  !any(repeatables, is_named(_, name))
}

fn is_named(repeatable: Repeatable, name: String) -> Bool {
  get_repeatable_history_name(repeatable) == name
}

fn removed_entry(name: String, history: List(HistoryRow)) -> Entry {
  Entry(
    name:,
    kind: Repeatable,
    state: Removed,
    applied_at: history
      |> filter(is_applied_run_named(_, name))
      |> last
      |> from_result
      |> then(get_finished_time),
    can_revert: False,
  )
}

fn is_applied_run_named(row: HistoryRow, name: String) -> Bool {
  get_applied_repeatable_name(row) == Ok(name)
}

fn get_finished_time(row: HistoryRow) -> Option(Timestamp) {
  row.finished_at
}

fn get_repeatable_state(
  repeatable: Repeatable,
  last_run: Option(HistoryRow),
) -> State {
  case then(last_run, get_row_sha256) == Some(repeatable.sha256) {
    True -> Applied
    False -> Pending(out_of_order: False)
  }
}

fn get_row_sha256(row: HistoryRow) -> Option(String) {
  row.sha256
}

fn get_down_lock(history: List(HistoryRow)) -> DownLock {
  case find_last_lock_change(history) {
    Ok(HistoryRow(action: LockDown, done_by:, started_at:, reason:, ..)) ->
      Locked(by: done_by, at: started_at, reason:)
    Ok(HistoryRow(done_by:, started_at:, reason:, ..)) ->
      Unlocked(by: done_by, at: started_at, reason:)
    Error(Nil) -> NeverLocked
  }
}

fn get_file_state(
  migration: Migration,
  row: Option(AppliedMigration),
  applied: List(AppliedMigration),
) -> State {
  case row {
    Some(row) -> get_applied_state(migration, lowercase(row.sha256))
    None -> Pending(out_of_order: is_out_of_order(migration, applied))
  }
}
