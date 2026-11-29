//// Plain SQL on a test database, to set up its state and to read it back.

import dream_migrate/error.{type DatabaseFailure}
import dream_migrate/internal/postgres/failure.{
  postgres_error_to_database_failure,
}
import dream_migrate/internal/postgres/history.{action_codec, outcome_codec}
import dream_migrate/internal/postgres/tables.{upgrade_tables}
import dream_migrate/report.{type Action, type Outcome}
import dream_postgres/codec.{nullable, text}
import dream_postgres/config.{type Config}
import dream_postgres/pool.{
  type Connection, start_pool, stop_pool, with_connection,
}
import dream_postgres/query.{affected, all, parameter, query, run_sql}
import dream_postgres/row.{single}
import gleam/option.{type Option}
import gleam/result.{map_error}

/// Runs `next` on one connection to the database of `config`.
pub fn with_connection_to(config: Config, next: fn(Connection) -> a) -> a {
  let assert Ok(pool) = start_pool(config)
  let assert Ok(result) = with_connection(pool, next)
  stop_pool(pool)
  result
}

/// Runs SQL that sets up a test.
pub fn run_setup_sql(config: Config, sql: String) -> Nil {
  use connection <- with_connection_to(config)
  let assert Ok(Nil) = run_sql(sql, connection)
  Nil
}

/// The values of the one text column that `sql` selects.
pub fn read_texts(config: Config, sql: String) -> List(String) {
  use connection <- with_connection_to(config)
  let assert Ok(values) = all(query(sql), single(text), connection)
  values
}

/// `_migrations` as cigogne 5.0.4 makes it, with one row that cigogne
/// wrote: its hash is in uppercase.
pub const cigogne_table =
  "CREATE TABLE IF NOT EXISTS public._migrations (
  id INTEGER PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name VARCHAR(255) NOT NULL,
  sha256 VARCHAR(64) NOT NULL,
  createdAt TIMESTAMP WITHOUT TIME ZONE NOT NULL,
  appliedAt TIMESTAMP NOT NULL DEFAULT NOW()
);
INSERT INTO _migrations (name, sha256, createdAt)
VALUES ('create_widgets', 'C23DA5E0C1B53C638DFA528D71362F7A0FC36FD534F38AF182A2D12504842CF7', '2026-01-01 09:00:00');"

/// A second row with the timestamp of the row of `cigogne_table`.
pub const same_timestamp_row =
  "INSERT INTO _migrations (name, sha256, createdAt)
VALUES ('add_widget_color', 'eaa725e1761ac5561f46c2e4782426bd7579a5c0636547fccf96aebdbe9d6f69', '2026-01-01 09:00:00');"

/// `_migrations` as the deploy script makes it, with one row that it
/// wrote: its hash is in lowercase.
pub const script_table =
  "CREATE TABLE IF NOT EXISTS public._migrations (
  id INTEGER PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name VARCHAR(255) NOT NULL,
  sha256 VARCHAR(64) NOT NULL,
  createdAt TIMESTAMP WITHOUT TIME ZONE NOT NULL,
  appliedAt TIMESTAMP NOT NULL DEFAULT NOW()
);
INSERT INTO public._migrations (name, sha256, createdAt)
VALUES ('create_widgets', 'c23da5e0c1b53c638dfa528d71362f7a0fc36fd534f38af182a2d12504842cf7', '2026-01-01 09:00:00');"

/// Runs SQL that a test checks, and gives what the database said.
pub fn run_checked_sql(
  config: Config,
  sql: String,
) -> Result(Nil, DatabaseFailure) {
  use connection <- with_connection_to(config)
  run_sql(sql, connection)
  |> map_error(postgres_error_to_database_failure)
}

/// One running history row of an up, and the same row closed as applied.
pub const running_row =
  "INSERT INTO _migration_history (action, migration, outcome)
VALUES ('up', '20260101090000-create_widgets', 'running');"

pub const close_row =
  "UPDATE _migration_history SET outcome = 'applied',
  finished_at = now() WHERE id = 1;"

/// Runs `next` on one connection to the database of `config`, after the
/// tables of Dream Migrate are made.
pub fn with_upgraded_connection(
  config: Config,
  next: fn(Connection) -> a,
) -> a {
  use connection <- with_connection_to(config)
  let assert Ok(Nil) = upgrade_tables(connection)
  next(connection)
}

/// Writes a closed history row with the action and the outcome, as the
/// adapter stores them.
pub fn insert_history_row(
  connection: Connection,
  action: Action,
  migration: Option(String),
  outcome: Outcome,
) -> Nil {
  let assert Ok(_inserted) =
    query(
      "INSERT INTO _migration_history (action, migration, outcome, finished_at) VALUES ($1, $2, $3, now())",
    )
    |> parameter(action_codec(), action)
    |> parameter(nullable(text), migration)
    |> parameter(outcome_codec(), outcome)
    |> affected(connection)
  Nil
}

/// A history row with every column set, after a first row that it
/// repairs.
pub const full_history_rows =
  "INSERT INTO _migration_history (action, migration, outcome, finished_at)
VALUES ('up', '20260101090000-create_widgets', 'failed', now());
INSERT INTO _migration_history (action, migration, sha256, outcome, finished_at, sql_state, error, reason, repairs, out_of_order, newest_applied, accepted_changed_file, settled_by_next_run)
VALUES ('up', '20260101090000-create_widgets', '1111111111111111111111111111111111111111111111111111111111111111', 'applied', now(), '22012', 'division by zero', 'fixed by hand', 1, true, '20260102090000-add_widget_color', true, true);"

/// Makes the tables of Dream Migrate, then runs SQL that sets up a test.
pub fn run_setup_sql_after_upgrade(config: Config, sql: String) -> Nil {
  use connection <- with_upgraded_connection(config)
  let assert Ok(Nil) = run_sql(sql, connection)
  Nil
}
