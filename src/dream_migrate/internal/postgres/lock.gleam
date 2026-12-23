//// One held connection with the session timeouts and the migration lock.

import dream_errors.{type Error, Timeout, get_cause}
import dream_migrate/database.{
  type LockedConnectionFailure, ConfigInvalid, ConnectFailed, LockTimedOut,
}
import dream_migrate/internal/postgres/failure.{
  postgres_error_to_database_failure,
}
import dream_migrate/settings.{type Settings}
import dream_postgres/config.{type Config}
import dream_postgres/error.{type PostgresError, InvalidConfig, PostgresError} as _
import dream_postgres/pool.{
  type Connection, run_with_connection, start_pool, stop_pool,
}
import dream_postgres/query.{run_sql}
import gleam/int.{to_string}
import gleam/result.{flatten, map_error, try}

/// The key of the session advisory lock that every run of Dream Migrate
/// takes: `pg_advisory_lock(2026112800001)`. It is the same in every app
/// and every version, so two runs on one database never overlap. Another
/// tool that takes this key holds up every run.
pub const lock_key = 2_026_112_800_001

/// Opens one connection, then sets the lock timeout with the statement
/// timeout of the settings. It takes the migration lock, runs `next`,
/// unlocks, then closes the connection. It gives what `next` gave.
pub fn run_with_locked_connection(
  config: Config,
  settings: Settings,
  next: fn(Connection) -> a,
) -> Result(a, LockedConnectionFailure) {
  use pool <- try(
    start_pool(config)
    |> map_error(start_failed),
  )
  let result =
    run_with_connection(pool, run: run_locked(settings, _, run: next))
    |> map_error(start_failed)
    |> flatten
  stop_pool(pool)
  result
}

fn run_locked(
  settings: Settings,
  connection: Connection,
  run next: fn(Connection) -> a,
) -> Result(a, LockedConnectionFailure) {
  use Nil <- try(
    run_sql(format_session_timeouts_sql(settings), connection)
    |> map_error(handle_connection_failure),
  )
  use Nil <- try(
    run_sql(lock_sql(), connection)
    |> map_error(handle_lock_failure),
  )
  let run_result = next(connection)
  // The pool stops right after, and PostgreSQL releases a session lock
  // when its connection closes, so a failed unlock leaves no lock behind.
  let _unlocked = run_sql(unlock_sql(), connection)
  Ok(run_result)
}

fn format_session_timeouts_sql(settings: Settings) -> String {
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

/// A config that is not valid is ConfigInvalid. Every other error of the
/// start of the pool, or of the checkout of its connection, is
/// ConnectFailed.
fn start_failed(error: Error(PostgresError)) -> LockedConnectionFailure {
  case get_cause(error) {
    PostgresError(reason: InvalidConfig(..), ..) ->
      ConfigInvalid(postgres_error_to_database_failure(error))
    _ -> handle_connection_failure(error)
  }
}

fn handle_connection_failure(
  error: Error(PostgresError),
) -> LockedConnectionFailure {
  ConnectFailed(postgres_error_to_database_failure(error))
}

fn handle_lock_failure(error: Error(PostgresError)) -> LockedConnectionFailure {
  case is_lock_wait_timeout(error) {
    True -> LockTimedOut(postgres_error_to_database_failure(error))
    False -> handle_connection_failure(error)
  }
}

/// Whether the wait for the lock ran out. dream_postgres gives the kind
/// Timeout to the lock timeout of the server, its statement timeout, and
/// the query timeout of the client.
fn is_lock_wait_timeout(error: Error(PostgresError)) -> Bool {
  case error {
    Timeout(..) -> True
    _ -> False
  }
}
