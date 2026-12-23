//// Plain values for the plan: migrations, repeatable files, applied rows
//// and history rows of a made-up widget shop. A test changes the fields
//// that it needs with a record update.

import dream_migrate/database.{
  type AppliedMigration, type HistoryRow, type NewRun, AppliedMigration,
  HistoryRow, NewRun,
}
import dream_migrate/error.{
  type DatabaseFailure, type Transaction, DatabaseFailure, InTransaction,
}
import dream_migrate/report.{Applied, Running, Up}
import gleam/option.{type Option, None, Some}
import gleam/time/timestamp.{type Timestamp, from_unix_seconds}

/// SQL fixture inputs and the data we expect the driver to receive.
pub type Migration {
  Migration(
    path: String,
    created_at: Timestamp,
    name: String,
    name_with_timestamp: String,
    sha256: String,
    up: String,
    down: Option(String),
    transaction: Transaction,
  )
}

pub type Repeatable {
  Repeatable(
    path: String,
    number: Int,
    name: String,
    sha256: String,
    up: String,
  )
}

pub type Folder {
  Folder(migrations: List(Migration), repeatables: List(Repeatable))
}

/// 2026-01-01 09:00:00 UTC.
pub fn day_one() -> Timestamp {
  from_unix_seconds(1_767_258_000)
}

/// 2026-01-02 09:00:00 UTC.
pub fn day_two() -> Timestamp {
  from_unix_seconds(1_767_344_400)
}

/// 2026-01-03 09:00:00 UTC.
pub fn day_three() -> Timestamp {
  from_unix_seconds(1_767_430_800)
}

/// The migration `20260101090000-create_widgets`.
pub fn create_widgets() -> Migration {
  Migration(
    path: "priv/migrations/20260101090000-create_widgets.sql",
    created_at: day_one(),
    name: "create_widgets",
    name_with_timestamp: "20260101090000-create_widgets",
    sha256: "261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35",
    up: "CREATE TABLE widgets (id bigint);",
    down: Some("DROP TABLE widgets;"),
    transaction: InTransaction,
  )
}

/// `create_widgets()` with no down section.
pub fn create_widgets_without_down() -> Migration {
  Migration(..create_widgets(), down: None)
}

/// The migration `20260102090000-add_widget_color`.
pub fn add_widget_color() -> Migration {
  Migration(
    path: "priv/migrations/20260102090000-add_widget_color.sql",
    created_at: day_two(),
    name: "add_widget_color",
    name_with_timestamp: "20260102090000-add_widget_color",
    sha256: "c3ffe34260e03fe770872d9a6588da08bb8ef9dec7377b32e9460e8d26dc3743",
    up: "ALTER TABLE widgets ADD COLUMN color text;",
    down: Some("ALTER TABLE widgets DROP COLUMN color;"),
    transaction: InTransaction,
  )
}

/// The repeatable file `repeatable/1_widget_kinds`.
pub fn widget_kinds() -> Repeatable {
  Repeatable(
    path: "priv/migrations/repeatable/1_widget_kinds.sql",
    number: 1,
    name: "1_widget_kinds",
    sha256: "4944b6d2e7d581f1f6e85bd0726c49ad89fc6bdbf9a5b676c39319f83be9301a",
    up: "INSERT INTO widget_kinds (id) VALUES ('gear') ON CONFLICT DO NOTHING;",
  )
}

/// The `_migrations` row of a migration, with the hash of its file.
pub fn applied_row(migration: Migration) -> AppliedMigration {
  AppliedMigration(
    name: migration.name,
    sha256: migration.sha256,
    created_at: migration.created_at,
    applied_at: day_three(),
  )
}

/// A closed history row of an up that applied `create_widgets`.
pub fn history_row() -> HistoryRow {
  HistoryRow(
    id: 1,
    action: Up,
    migration: Some("20260101090000-create_widgets"),
    sha256: Some(create_widgets().sha256),
    started_at: day_three(),
    finished_at: Some(day_three()),
    done_by: "migrator",
    outcome: Applied,
    sql_state: None,
    error: None,
    reason: None,
    repairs: None,
    out_of_order: False,
    newest_applied: None,
    accepted_changed_file: False,
    settled_by_next_run: False,
  )
}

/// A history row as the database gives it back with every time set to
/// 1970-01-01: `history_row()` as user `dream`.
pub fn stored_row() -> HistoryRow {
  HistoryRow(
    ..history_row(),
    started_at: from_unix_seconds(0),
    finished_at: Some(from_unix_seconds(0)),
    done_by: "dream",
  )
}

/// The history row that an up of `create_widgets` starts.
pub fn new_up_run() -> NewRun {
  NewRun(
    action: Up,
    migration: Some("20260101090000-create_widgets"),
    sha256: Some(create_widgets().sha256),
    outcome: Running,
    reason: None,
    repairs: None,
    out_of_order: False,
    newest_applied: None,
    accepted_changed_file: False,
  )
}

/// What PostgreSQL says about a division by zero.
pub fn division_by_zero() -> DatabaseFailure {
  DatabaseFailure(
    sql_state: Some("22012"),
    message: "division by zero",
    detail: None,
    hint: None,
    position: None,
    described: "failed: division by zero",
  )
}
