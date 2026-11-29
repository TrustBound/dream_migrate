//// Plain SQL on a test database, to set up its state and to read it back.

import dream_postgres/codec.{text}
import dream_postgres/config.{type Config}
import dream_postgres/pool.{
  type Connection, start_pool, stop_pool, with_connection,
}
import dream_postgres/query.{all, query, run_sql}
import dream_postgres/row.{single}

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
