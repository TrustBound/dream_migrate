//// Inject a failure at the database boundary. Dream Migrate translates it
//// into the public error delivered to callers.

import dream_errors.{type Error}
import dream_migrate/database.{
  type Database, type LockedConnectionFailure, BookkeepingFailed, ConfigInvalid,
  ConnectFailed, Database, LockTimedOut, SectionFailed, SharedTimestamps,
  UpgradeFailed,
}
import dream_migrate/error.{
  type DatabaseFailure, type DatabaseReason, type DatabaseStep,
  type MigrateError, Connecting, DatabaseFault, InTransaction, MigrateError,
  MigrationFailed, MigrationNotRecorded, NoTransaction, ReadingApplied,
  ReadingHistory, StartingPool, TakingLock, UpgradingTables, WritingHistory,
}
import dream_migrate/migration.{apply_migrations}
import dream_migrate/report.{type SharedTimestamp}
import dream_migrate/settings.{folder, settings}
import fixtures/journal.{record_runs}

pub fn run_conflict(rows: List(SharedTimestamp)) -> Error(MigrateError) {
  run_failure(
    Database(..record_runs([], []).database, upgrade_tables: fn(_) {
      Error(SharedTimestamps(rows))
    }),
  )
}

pub fn run_connection_failure(
  failure: LockedConnectionFailure,
) -> Error(MigrateError) {
  run_failure(
    Database(..record_runs([], []).database, with_locked_connection: fn(_, _) {
      Error(failure)
    }),
  )
}

pub fn run_database_failure(
  step: DatabaseStep,
  failure: DatabaseFailure,
) -> Error(MigrateError) {
  let base = record_runs([], []).database
  run_at_step(step, failure, base)
}

pub fn run_failed_migration(input: MigrateError) -> Error(MigrateError) {
  let base = record_runs([], []).database
  let assert MigrateError(_, DatabaseFault(reason)) = input
  run_at_section(reason, base)
}

fn run_sql_failure(
  database: Database(Nil),
  mode: String,
) -> Error(MigrateError) {
  let assert Error(error) =
    apply_migrations(
      database,
      settings() |> folder("test/fixtures/failures/" <> mode),
    )
  error
}

fn run_failure(database: Database(Nil)) -> Error(MigrateError) {
  let assert Error(error) =
    apply_migrations(
      database,
      settings() |> folder("test/fixtures/runs/order_both"),
    )
  error
}

fn set_failure(
  step: DatabaseStep,
  failure: DatabaseFailure,
  base: Database(Nil),
) -> Database(Nil) {
  case step {
    UpgradingTables ->
      Database(..base, upgrade_tables: fn(_) { Error(UpgradeFailed(failure)) })
    ReadingApplied -> Database(..base, read_applied: fn(_) { Error(failure) })
    ReadingHistory -> Database(..base, read_history: fn(_) { Error(failure) })
    WritingHistory -> Database(..base, start_run: fn(_, _) { Error(failure) })
    _ -> panic as "Connection failures happen before the first database step"
  }
}

fn run_at_step(
  step: DatabaseStep,
  failure: DatabaseFailure,
  base: Database(Nil),
) {
  case step {
    StartingPool -> run_connection_failure(ConfigInvalid(failure))
    TakingLock -> run_connection_failure(LockTimedOut(failure))
    Connecting -> run_connection_failure(ConnectFailed(failure))
    _ -> run_failure(set_failure(step, failure, base))
  }
}

fn run_at_section(reason: DatabaseReason, base: Database(Nil)) {
  case reason {
    MigrationFailed(InTransaction, failure) ->
      run_sql_failure(
        Database(..base, run_in_transaction: fn(_, _) { Error(failure) }),
        "inside",
      )
    MigrationFailed(NoTransaction, failure) ->
      run_sql_failure(
        Database(..base, run_without_transaction: fn(_, _) {
          Error(SectionFailed(failure))
        }),
        "outside",
      )
    MigrationNotRecorded(failure) ->
      run_sql_failure(
        Database(..base, run_without_transaction: fn(_, _) {
          Error(BookkeepingFailed(failure))
        }),
        "outside",
      )
    _ -> panic as "The fixture must describe a SQL or bookkeeping failure"
  }
}
