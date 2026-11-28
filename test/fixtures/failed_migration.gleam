//// Migrations that the database refused, as a database module of Dream
//// Migrate reports them.

import dream_migrate/error.{
  type DatabaseFailure, type MigrateError, type Transaction, DatabaseFailure,
  DatabaseFault, MigrateError, MigrationFailed, MigrationNotRecorded,
  NoTransaction,
}
import gleam/option.{None, Some}

const path = "priv/migrations/20260103090000-index_widget_color.sql"

const message = "CREATE INDEX CONCURRENTLY cannot run inside a transaction block"

/// A migration that the database refused with `sql_state`.
pub fn failed_migration(
  transaction: Transaction,
  sql_state: String,
) -> MigrateError {
  MigrateError(
    path: Some(path),
    reason: DatabaseFault(MigrationFailed(
      transaction:,
      failure: DatabaseFailure(
        sql_state: Some(sql_state),
        message:,
        detail: None,
        hint: None,
        position: None,
        described: "ERROR " <> sql_state <> ": " <> message,
      ),
    )),
  )
}

/// A migration outside a transaction that the database refused without a
/// SQLSTATE.
pub fn failed_migration_without_sql_state() -> MigrateError {
  MigrateError(
    path: Some(path),
    reason: DatabaseFault(MigrationFailed(
      transaction: NoTransaction,
      failure: DatabaseFailure(
        sql_state: None,
        message:,
        detail: None,
        hint: None,
        position: None,
        described: "ERROR: " <> message,
      ),
    )),
  )
}

/// What the database says when it refuses a connection.
pub fn connection_refused() -> DatabaseFailure {
  DatabaseFailure(
    sql_state: None,
    message: "connection refused",
    detail: None,
    hint: None,
    position: None,
    described: "connection refused",
  )
}

/// A migration outside a transaction whose SQL was applied, but whose
/// bookkeeping failed.
pub fn not_recorded_migration() -> MigrateError {
  MigrateError(
    path: Some(path),
    reason: DatabaseFault(MigrationNotRecorded(failure: connection_refused())),
  )
}
