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
  create_rollback_failure, run_transaction, transaction,
}
import gleam/function.{identity}
import gleam/result.{map_error, replace, try}

/// Runs the SQL and its bookkeeping in one transaction. On a failure the
/// transaction rolls back, and nothing of it is applied.
pub fn run_in_transaction(
  step: Step,
  connection: Connection,
) -> Result(Nil, DatabaseFailure) {
  run_transaction_body(connection, run: run_step(step, _))
  |> map_error(postgres_error_to_database_failure)
}

/// Runs the SQL outside a transaction, then its bookkeeping and the close
/// of its history row as applied, in one transaction.
pub fn run_without_transaction(
  step: Step,
  connection: Connection,
) -> Result(Nil, StepFailure) {
  use Nil <- try(
    run_sql(step.sql, connection)
    |> map_error(handle_section_failure),
  )
  run_transaction_body(connection, run: store_applied_step(step, _))
  |> map_error(handle_bookkeeping_failure)
}

fn run_transaction_body(
  connection: Connection,
  run body: fn(Connection) -> Result(Nil, Error(PostgresError)),
) -> Result(Nil, Error(PostgresError)) {
  transaction(
    connection,
    database: identity,
    rollback_also_failed: create_rollback_failure,
  )
  |> run_transaction(body)
}

fn run_step(
  step: Step,
  connection: Connection,
) -> Result(Nil, Error(PostgresError)) {
  use Nil <- try(run_sql(step.sql, connection))
  apply_bookkeeping(step.bookkeeping, connection)
}

fn store_applied_step(
  step: Step,
  connection: Connection,
) -> Result(Nil, Error(PostgresError)) {
  use Nil <- try(apply_bookkeeping(step.bookkeeping, connection))
  query(
    "UPDATE _migration_history SET outcome = 'applied', finished_at = now() WHERE id = $1",
  )
  |> parameter(int, step.history_id)
  |> affected(connection)
  |> replace(Nil)
}

fn apply_bookkeeping(
  bookkeeping: Bookkeeping,
  connection: Connection,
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

fn handle_section_failure(error: Error(PostgresError)) -> StepFailure {
  SectionFailed(postgres_error_to_database_failure(error))
}

fn handle_bookkeeping_failure(error: Error(PostgresError)) -> StepFailure {
  BookkeepingFailed(postgres_error_to_database_failure(error))
}
