//// Runs that look at their own connection and send what they see to the
//// test, so a test can check the session that Dream Migrate set up.

import dream_errors.{type Error}
import dream_migrate/database.{type LockedConnectionFailure}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/postgres/lock.{with_locked_connection}
import dream_migrate/report.{type Report, Report}
import dream_migrate/settings.{type Settings}
import dream_postgres/codec.{bool, int, text}
import dream_postgres/config.{type Config}
import dream_postgres/pool.{type Connection, start_pool, stop_pool}
import dream_postgres/query.{all, one, parameter, query}
import dream_postgres/row.{column, row, single}
import gleam/erlang/process.{type Subject, send, spawn}
import gleam/option.{None}

/// What a run saw on its own connection.
pub type SessionFacts {
  SessionFacts(locks: Int, lock_timeout: String, statement_timeout: String)
}

/// A run that does nothing.
pub fn empty_run(
  _connection: Connection,
) -> Result(Report, Error(MigrateError)) {
  Ok(Report(ran: [], down_lock: None))
}

/// A run that sends the advisory locks that its connection holds and its
/// two timeouts.
pub fn send_session_facts(
  connection: Connection,
  facts: Subject(SessionFacts),
) -> Result(Report, Error(MigrateError)) {
  let assert Ok(found) = one(session_query(), session_reader(), connection)
  send(facts, found)
  Ok(Report(ran: [], down_lock: None))
}

/// A second run on the same database, with its own config and settings.
pub type SecondRun {
  SecondRun(config: Config, settings: Settings)
}

/// What a second run gave.
pub type SecondRunResult =
  Result(Result(Report, Error(MigrateError)), LockedConnectionFailure)

/// A run that, while it holds the lock, starts `second` and sends what it
/// gave.
pub fn send_second_run(
  _connection: Connection,
  second: SecondRun,
  results: Subject(SecondRunResult),
) -> Result(Report, Error(MigrateError)) {
  send(
    results,
    with_locked_connection(second.config, second.settings, empty_run),
  )
  Ok(Report(ran: [], down_lock: None))
}

/// A run that, while it holds the lock, starts `second` in another
/// process, ends the connection of `second` while it waits for the lock,
/// and sends what `second` gave.
pub fn send_lost_second_run(
  connection: Connection,
  second: SecondRun,
  results: Subject(SecondRunResult),
) -> Result(Report, Error(MigrateError)) {
  let _waiting = spawn(send_waiting_run(second, results))
  terminate_waiting_backend(connection, 1000)
  Ok(Report(ran: [], down_lock: None))
}

fn send_waiting_run(
  second: SecondRun,
  results: Subject(SecondRunResult),
) -> fn() -> Nil {
  fn() {
    send(
      results,
      with_locked_connection(second.config, second.settings, empty_run),
    )
  }
}

fn terminate_waiting_backend(connection: Connection, attempts: Int) -> Nil {
  case all(waiting_backend_query(), single(int), connection), attempts {
    Ok([pid, ..]), _ -> terminate_backend(connection, pid)
    _, 0 -> Nil
    _, _ -> terminate_waiting_backend(connection, attempts - 1)
  }
}

fn terminate_backend(connection: Connection, pid: Int) -> Nil {
  let assert Ok(_terminated) =
    one(
      query("SELECT pg_terminate_backend($1)") |> parameter(int, pid),
      single(bool),
      connection,
    )
  Nil
}

fn waiting_backend_query() {
  query(
    "SELECT pid FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock' AND pid <> pg_backend_pid()",
  )
}

/// The advisory locks that any connection holds on the database of
/// `config`.
pub fn advisory_lock_count(config: Config) -> Int {
  let assert Ok(connection) = start_pool(config)
  let assert Ok(count) =
    one(
      query(
        "SELECT count(*)::int FROM pg_locks WHERE locktype = 'advisory' AND database = (SELECT oid FROM pg_database WHERE datname = current_database())",
      ),
      codec_count(),
      connection,
    )
  stop_pool(connection)
  count
}

fn codec_count() {
  single(int)
}

fn session_query() {
  query(
    "SELECT (SELECT count(*)::int FROM pg_locks WHERE locktype = 'advisory' AND pid = pg_backend_pid() AND granted), current_setting('lock_timeout'), current_setting('statement_timeout')",
  )
}

fn session_reader() {
  use locks <- column(int)
  use lock_timeout <- column(text)
  use statement_timeout <- column(text)
  row(SessionFacts(locks:, lock_timeout:, statement_timeout:))
}

/// A run that ends its own connection, as a crash would, so that the
/// unlock after it fails.
pub fn cut_own_connection(
  connection: Connection,
) -> Result(Report, Error(MigrateError)) {
  let _cut =
    one(
      query("SELECT pg_terminate_backend(pg_backend_pid())"),
      single(bool),
      connection,
    )
  Ok(Report(ran: [], down_lock: None))
}
