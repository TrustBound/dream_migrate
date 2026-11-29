//// The SQL of a migration and its bookkeeping, inside or outside a
//// transaction.

import dream_errors.{type Error}
import dream_migrate/database.{
  type Bookkeeping, type Step, type StepFailure, BookkeepingFailed,
  DeleteApplied, InsertApplied, NoBookkeeping, SectionFailed,
}
import dream_migrate/error.{type DatabaseFailure}
import dream_migrate/internal/postgres/failure.{
  postgres_error_to_database_failure,
}
import dream_postgres/codec.{int, text, timestamp}
import dream_postgres/error.{type PostgresError} as _
import dream_postgres/pool.{type Connection}
import dream_postgres/query.{affected, parameter, query, run_sql}
import dream_postgres/transaction.{
  keep_both_errors, run_transaction, transaction,
}
import gleam/function.{identity}
import gleam/result.{map_error, replace, try}

/// Runs the SQL and its bookkeeping in one transaction. On a failure the
/// transaction rolls back, and nothing of it is applied.
pub fn run_in_transaction(
  connection: Connection,
  step: Step,
) -> Result(Nil, DatabaseFailure) {
  in_transaction(connection, run_step(_, step))
  |> map_error(postgres_error_to_database_failure)
}

/// Runs the SQL outside a transaction, then its bookkeeping and the close
/// of its history row as applied, in one transaction.
pub fn run_without_transaction(
  connection: Connection,
  step: Step,
) -> Result(Nil, StepFailure) {
  use Nil <- try(
    run_sql(step.sql, connection)
    |> map_error(section_failed),
  )
  in_transaction(connection, record_applied(_, step))
  |> map_error(bookkeeping_failed)
}

fn in_transaction(
  connection: Connection,
  body: fn(Connection) -> Result(Nil, Error(PostgresError)),
) -> Result(Nil, Error(PostgresError)) {
  transaction(
    connection,
    database: identity,
    rollback_also_failed: keep_both_errors,
  )
  |> run_transaction(body)
}

fn run_step(
  connection: Connection,
  step: Step,
) -> Result(Nil, Error(PostgresError)) {
  use Nil <- try(run_sql(step.sql, connection))
  keep_books(connection, step.bookkeeping)
}

fn record_applied(
  connection: Connection,
  step: Step,
) -> Result(Nil, Error(PostgresError)) {
  use Nil <- try(keep_books(connection, step.bookkeeping))
  query(
    "UPDATE _migration_history SET outcome = 'applied', finished_at = now() WHERE id = $1",
  )
  |> parameter(int, step.history_id)
  |> affected(connection)
  |> replace(Nil)
}

fn keep_books(
  connection: Connection,
  bookkeeping: Bookkeeping,
) -> Result(Nil, Error(PostgresError)) {
  case bookkeeping {
    InsertApplied(name:, sha256:, created_at:) ->
      query(
        "INSERT INTO _migrations (name, sha256, createdAt) VALUES ($1, $2, $3)",
      )
      |> parameter(text, name)
      |> parameter(text, sha256)
      |> parameter(timestamp, created_at)
      |> affected(connection)
      |> replace(Nil)
    DeleteApplied(created_at:) ->
      query("DELETE FROM _migrations WHERE createdAt = $1")
      |> parameter(timestamp, created_at)
      |> affected(connection)
      |> replace(Nil)
    NoBookkeeping -> Ok(Nil)
  }
}

fn section_failed(error: Error(PostgresError)) -> StepFailure {
  SectionFailed(postgres_error_to_database_failure(error))
}

fn bookkeeping_failed(error: Error(PostgresError)) -> StepFailure {
  BookkeepingFailed(postgres_error_to_database_failure(error))
}
