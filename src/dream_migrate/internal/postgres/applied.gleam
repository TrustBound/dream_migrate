//// The rows of `_migrations`.

import dream_migrate/database.{type AppliedMigration, AppliedMigration}
import dream_migrate/error.{type DatabaseFailure}
import dream_migrate/internal/postgres/failure.{
  postgres_error_to_database_failure,
}
import dream_migrate/internal/postgres/table.{load_table_presence}
import dream_postgres/codec.{text, timestamp}
import dream_postgres/pool.{type Connection}
import dream_postgres/query.{all, query}
import dream_postgres/row.{column, row}
import gleam/result.{map_error, try}

/// The applied migrations, oldest first, and in the order that they were
/// applied when they share a timestamp. A database with no `_migrations`
/// table yet has none.
pub fn load_applied(
  connection: Connection,
) -> Result(List(AppliedMigration), DatabaseFailure) {
  use exists <- try(load_table_presence("_migrations", connection))
  case exists {
    True -> load_applied_rows(connection)
    False -> Ok([])
  }
}

fn load_applied_rows(
  connection: Connection,
) -> Result(List(AppliedMigration), DatabaseFailure) {
  query(
    "SELECT name::text, sha256::text, createdAt, appliedAt FROM _migrations ORDER BY createdAt, id",
  )
  |> all(applied_reader(), connection)
  |> map_error(postgres_error_to_database_failure)
}

fn applied_reader() {
  use name <- column(text)
  use sha256 <- column(text)
  use created_at <- column(timestamp)
  use applied_at <- column(timestamp)
  row(AppliedMigration(name:, sha256:, created_at:, applied_at:))
}
