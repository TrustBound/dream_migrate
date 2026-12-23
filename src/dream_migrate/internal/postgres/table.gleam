//// Whether a table of Dream Migrate exists yet.

import dream_migrate/error.{type DatabaseFailure}
import dream_migrate/internal/postgres/failure.{
  postgres_error_to_database_failure,
}
import dream_postgres/codec.{bool, text}
import dream_postgres/pool.{type Connection}
import dream_postgres/query.{one, parameter, query}
import dream_postgres/row.{single}
import gleam/result.{map_error}

/// Whether the table `name` is on the search path.
pub fn load_table_presence(
  name: String,
  connection: Connection,
) -> Result(Bool, DatabaseFailure) {
  query("SELECT to_regclass($1) IS NOT NULL")
  |> parameter(text, name)
  |> one(single(bool), connection)
  |> map_error(postgres_error_to_database_failure)
}
