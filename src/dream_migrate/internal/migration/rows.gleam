//// Relate an applied migration to its file by timestamp, and classify
//// history rows consistently during validation, recovery and execution.

import dream_migrate/database.{type AppliedMigration, type HistoryRow}
import dream_migrate/internal/migration/folder.{type Migration}
import dream_migrate/report.{Down, Repair, Running, Up}
import gleam/list.{any}
import gleam/option.{Some}
import gleam/order.{type Order}
import gleam/time/timestamp.{type Timestamp, compare}

pub fn repairs(row: HistoryRow, failed_id: Int) -> Bool {
  row.action == Repair && row.repairs == Some(failed_id)
}

pub fn is_file_of(migration: Migration, row: AppliedMigration) -> Bool {
  row.created_at == migration.created_at
}

pub fn has_created_at(row: AppliedMigration, created_at: Timestamp) -> Bool {
  row.created_at == created_at
}

pub fn by_created_at(one: AppliedMigration, other: AppliedMigration) -> Order {
  compare(one.created_at, other.created_at)
}

pub fn is_running(row: HistoryRow) -> Bool {
  row.outcome == Running
}

pub fn is_migration_action(row: HistoryRow) -> Bool {
  row.action == Up || row.action == Down
}

pub fn has_no_file(row: AppliedMigration, migrations: List(Migration)) -> Bool {
  !any(migrations, is_file_of(_, row))
}
