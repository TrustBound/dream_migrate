//// The tables of Dream Migrate: made on a new database, upgraded on a
//// database that cigogne or a script used before.

import dream_errors.{type Error}
import dream_migrate/database.{
  type UpgradeFailure, SharedTimestamps, UpgradeFailed,
}
import dream_migrate/internal/postgres/failure.{
  postgres_error_to_database_failure,
}
import dream_migrate/report.{type SharedTimestamp, SharedTimestamp}
import dream_postgres/codec.{array, bool, text, timestamp}
import dream_postgres/error.{type PostgresError}
import dream_postgres/pool.{type Connection}
import dream_postgres/query.{all, one, query, run_sql}
import dream_postgres/row.{column, row, single}
import gleam/result.{map_error, try}
import gleam/string.{join}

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

/// `_migration_history`: one row per action, append-only.
const create_history =
  "CREATE TABLE IF NOT EXISTS _migration_history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  action text NOT NULL
    CHECK (action IN ('up', 'down', 'repair', 'lock_down', 'unlock_down')),
  migration text,
  sha256 text,
  started_at timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz,
  done_by text NOT NULL DEFAULT current_user,
  outcome text NOT NULL
    CHECK (outcome IN ('running', 'applied', 'rolled_back', 'failed')),
  sql_state text,
  error text,
  reason text,
  repairs bigint REFERENCES _migration_history (id),
  out_of_order boolean NOT NULL DEFAULT false,
  newest_applied text,
  accepted_changed_file boolean NOT NULL DEFAULT false,
  settled_by_next_run boolean NOT NULL DEFAULT false,
  CHECK ((action IN ('lock_down', 'unlock_down')) = (migration IS NULL))
);"

/// A row is closed once: from running to its outcome, and never changed
/// or deleted after that. The history is never emptied.
const create_history_guard =
  "CREATE OR REPLACE FUNCTION _migration_history_guard()
RETURNS trigger AS $$
BEGIN
  IF TG_OP IN ('DELETE', 'TRUNCATE') THEN
    RAISE EXCEPTION '_migration_history is append-only';
  END IF;
  IF OLD.outcome <> 'running' OR NEW.outcome = 'running' THEN
    RAISE EXCEPTION 'a _migration_history row is closed once';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;
CREATE OR REPLACE TRIGGER _migration_history_rows
  BEFORE UPDATE OR DELETE ON _migration_history
  FOR EACH ROW EXECUTE FUNCTION _migration_history_guard();
CREATE OR REPLACE TRIGGER _migration_history_truncate
  BEFORE TRUNCATE ON _migration_history
  FOR EACH STATEMENT EXECUTE FUNCTION _migration_history_guard();"

/// Makes or upgrades the tables of Dream Migrate. When `_migrations` has
/// rows that share a timestamp, it changes nothing and names them. Else
/// the statements go in one message, which PostgreSQL runs as one
/// transaction, so a failure changes nothing. Safe to run again.
pub fn apply_table_upgrades(
  connection: Connection,
) -> Result(Nil, UpgradeFailure) {
  use shared <- try(
    load_shared_timestamps(connection) |> map_error(handle_upgrade_failure),
  )
  case shared {
    [] ->
      run_sql(upgrade_sql(), connection) |> map_error(handle_upgrade_failure)
    _ -> Error(SharedTimestamps(shared))
  }
}

/// The timestamps of `_migrations` that more than one row has. None when
/// the table does not exist yet.
pub fn load_shared_timestamps(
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

fn handle_upgrade_failure(error: Error(PostgresError)) -> UpgradeFailure {
  UpgradeFailed(postgres_error_to_database_failure(error))
}

fn upgrade_sql() -> String {
  [
    create_migrations,
    lowercase_hashes,
    add_unique_key,
    create_history,
    create_history_guard,
  ]
  |> join("\n")
}
