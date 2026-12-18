//// How the next run closes a history row that a crashed run left
//// running. The next run holds the lock, so the crashed run is gone, and
//// the state of `_migrations` says what it did.

import dream_migrate/database.{type AppliedMigration, type HistoryRow}
import dream_migrate/error.{InTransaction, NoTransaction}
import dream_migrate/internal/migration/folder.{type Folder, type Migration}
import dream_migrate/report.{
  type Outcome, Applied, Down, Failed, LockDown, Repair, RolledBack, UnlockDown,
  Up,
}
import gleam/list.{any, find}
import gleam/option.{type Option, Some}
import gleam/string.{starts_with}

/// The outcome to close a running row with:
/// - up: applied when `_migrations` has the migration; else rolled_back
///   inside a transaction, failed outside one (it may be half applied);
/// - down: the same, the other way round;
/// - a repeatable file: rolled_back, because it runs in a transaction
///   and is safe to run again;
/// - a migration with no file, or any other row: failed, so a person
///   looks at it.
pub fn settled_outcome(
  row: HistoryRow,
  folder: Folder,
  applied: List(AppliedMigration),
) -> Outcome {
  case row.action, find_migration(folder, row.migration) {
    Up, Ok(migration) -> up_outcome(migration, is_applied(migration, applied))
    Down, Ok(migration) ->
      down_outcome(migration, is_applied(migration, applied))
    Up, Error(Nil) | Down, Error(Nil) -> repeatable_or_unknown(row.migration)
    Repair, _ | LockDown, _ | UnlockDown, _ -> Failed
  }
}

fn find_migration(
  folder: Folder,
  name: Option(String),
) -> Result(Migration, Nil) {
  find(folder.migrations, has_name(_, name))
}

fn has_name(migration: Migration, name: Option(String)) -> Bool {
  Some(migration.name_with_timestamp) == name
}

fn is_applied(migration: Migration, applied: List(AppliedMigration)) -> Bool {
  any(applied, is_row_of(_, migration))
}

fn is_row_of(row: AppliedMigration, migration: Migration) -> Bool {
  row.created_at == migration.created_at
}

fn up_outcome(migration: Migration, applied: Bool) -> Outcome {
  case applied, migration.transaction {
    True, _ -> Applied
    False, InTransaction -> RolledBack
    False, NoTransaction -> Failed
  }
}

fn down_outcome(migration: Migration, applied: Bool) -> Outcome {
  case applied, migration.transaction {
    False, _ -> Applied
    True, InTransaction -> RolledBack
    True, NoTransaction -> Failed
  }
}

fn repeatable_or_unknown(name: Option(String)) -> Outcome {
  case name {
    Some(name) -> repeatable_outcome(starts_with(name, "repeatable/"))
    _ -> Failed
  }
}

fn repeatable_outcome(is_repeatable: Bool) -> Outcome {
  case is_repeatable {
    True -> RolledBack
    False -> Failed
  }
}
