//// One held connection with the session timeouts and the migration lock.

import dream_errors.{type Error, Timeout}
import dream_migrate/database.{
  type LockedConnectionFailure, ConnectFailed, LockTimedOut,
}
import dream_migrate/error.{type MigrateError}
import dream_migrate/postgres/failure.{postgres_error_to_database_failure}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{type Settings}
import dream_postgres/config.{type Config}
import dream_postgres/error.{type PostgresError} as _
import dream_postgres/pool.{
  type Connection, start_pool, stop_pool, with_connection,
}
import dream_postgres/query.{run_sql}
import gleam/int.{to_string}
import gleam/result.{flatten, map_error, try}

/// The key of the session advisory lock that every run of Dream Migrate
/// takes: `pg_advisory_lock(2026112800001)`. It is the same in every app
/// and every version, so two runs on one database never overlap. Another
/// tool that takes this key holds up every run.
pub const lock_key = 2_026_112_800_001

/// Opens one connection, sets the lock timeout and the statement timeout
/// of the settings, takes the migration lock, runs `next`, unlocks, and
/// closes the connection.
pub fn with_locked_connection(
  config: Config,
  settings: Settings,
  next: fn(Connection) -> Result(Report, Error(MigrateError)),
) -> Result(Result(Report, Error(MigrateError)), LockedConnectionFailure) {
  use pool <- try(
    start_pool(config)
    |> map_error(connect_failed),
  )
  let result =
    with_connection(pool, run_locked(_, settings, next))
    |> map_error(connect_failed)
    |> flatten
  stop_pool(pool)
  result
}

fn run_locked(
  connection: Connection,
  settings: Settings,
  next: fn(Connection) -> Result(Report, Error(MigrateError)),
) -> Result(Result(Report, Error(MigrateError)), LockedConnectionFailure) {
  use Nil <- try(
    run_sql(session_timeouts_sql(settings), connection)
    |> map_error(connect_failed),
  )
  use Nil <- try(
    run_sql(lock_sql(), connection)
    |> map_error(lock_failed),
  )
  let run_result = next(connection)
  // The pool stops right after, and PostgreSQL releases a session lock
  // when its connection closes, so a failed unlock leaves no lock behind.
  let _unlocked = run_sql(unlock_sql(), connection)
  Ok(run_result)
}

fn session_timeouts_sql(settings: Settings) -> String {
  "SET lock_timeout = "
  <> to_string(settings.lock_timeout_milliseconds)
  <> "; SET statement_timeout = "
  <> to_string(settings.statement_timeout_milliseconds)
}

fn lock_sql() -> String {
  "SELECT pg_advisory_lock(" <> to_string(lock_key) <> ")"
}

fn unlock_sql() -> String {
  "SELECT pg_advisory_unlock(" <> to_string(lock_key) <> ")"
}

fn connect_failed(error: Error(PostgresError)) -> LockedConnectionFailure {
  ConnectFailed(postgres_error_to_database_failure(error))
}

fn lock_failed(error: Error(PostgresError)) -> LockedConnectionFailure {
  case is_lock_wait_timeout(error) {
    True -> LockTimedOut(postgres_error_to_database_failure(error))
    False -> connect_failed(error)
  }
}

/// Whether the wait for the lock ran out. dream_postgres gives the lock
/// timeout and the statement timeout of the server, and the query timeout
/// of the client, the kind Timeout.
fn is_lock_wait_timeout(error: Error(PostgresError)) -> Bool {
  case error {
    Timeout(..) -> True
    _ -> False
  }
}
