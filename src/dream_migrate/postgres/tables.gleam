//// The tables of Dream Migrate: made on a new database, upgraded on a
//// database that cigogne or a script used before.

import dream_errors.{type Error}
import dream_migrate/database.{
  type UpgradeFailure, SharedTimestamps, UpgradeFailed,
}
import dream_migrate/postgres/failure.{postgres_error_to_database_failure}
import dream_migrate/report.{type SharedTimestamp, SharedTimestamp}
import dream_postgres/codec.{array, bool, text, timestamp}
import dream_postgres/error.{type PostgresError}
import dream_postgres/pool.{type Connection}
import dream_postgres/query.{all, one, query, run_sql}
import dream_postgres/row.{column, row, single}
import gleam/result.{map_error, try}

/// `_migrations` as cigogne and the deploy script make it.
const create_migrations =
  "CREATE TABLE IF NOT EXISTS _migrations (
  id INTEGER PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name VARCHAR(255) NOT NULL,
  sha256 VARCHAR(64) NOT NULL,
  createdAt TIMESTAMP WITHOUT TIME ZONE NOT NULL,
  appliedAt TIMESTAMP NOT NULL DEFAULT NOW()
);"

/// cigogne writes hashes in uppercase. Dream Migrate writes and compares
/// lowercase.
const lowercase_hashes =
  "UPDATE _migrations SET sha256 = lower(sha256)
  WHERE sha256 <> lower(sha256);"

/// One applied migration per timestamp. Two rows with one timestamp make
/// this fail, and the upgrade changes nothing.
const add_unique_key =
  "DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = '_migrations_created_at_unique'
      AND conrelid = '_migrations'::regclass
  ) THEN
    ALTER TABLE _migrations
      ADD CONSTRAINT _migrations_created_at_unique UNIQUE (createdAt);
  END IF;
END
$$;"

/// Makes or upgrades the tables of Dream Migrate. When `_migrations` has
/// rows that share a timestamp, it changes nothing and names them. Else
/// the statements go in one message, which PostgreSQL runs as one
/// transaction, so a failure changes nothing. Safe to run again.
pub fn upgrade_tables(connection: Connection) -> Result(Nil, UpgradeFailure) {
  use shared <- try(
    read_shared_timestamps(connection) |> map_error(upgrade_failed),
  )
  case shared {
    [] -> run_sql(upgrade_sql(), connection) |> map_error(upgrade_failed)
    _ -> Error(SharedTimestamps(shared))
  }
}

/// The timestamps of `_migrations` that more than one row has. None when
/// the table does not exist yet.
pub fn read_shared_timestamps(
  connection: Connection,
) -> Result(List(SharedTimestamp), Error(PostgresError)) {
  use exists <- try(
    query("SELECT to_regclass('_migrations') IS NOT NULL")
    |> one(single(bool), connection),
  )
  case exists {
    True ->
      query(
        "SELECT createdAt, array_agg(name::text ORDER BY id) FROM _migrations GROUP BY createdAt HAVING count(*) > 1 ORDER BY createdAt",
      )
      |> all(shared_timestamp_reader(), connection)
    False -> Ok([])
  }
}

fn shared_timestamp_reader() {
  use created_at <- column(timestamp)
  use names <- column(array(text))
  row(SharedTimestamp(created_at:, names:))
}

fn upgrade_failed(error: Error(PostgresError)) -> UpgradeFailure {
  UpgradeFailed(postgres_error_to_database_failure(error))
}

fn upgrade_sql() -> String {
  create_migrations <> "\n" <> lowercase_hashes <> "\n" <> add_unique_key
}
