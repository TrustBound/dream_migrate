import dream_errors.{type Error}
import dream_migrate/error.{
  type DatabaseFailure, type MigrateError, get_database_failure,
}
import gleam/option.{type Option, then}

/// The SQLSTATE of a migration that the database refused.
pub fn failed_sql_state(error: Error(MigrateError)) -> Option(String) {
  get_database_failure(error)
  |> then(sql_state)
}

fn sql_state(failure: DatabaseFailure) -> Option(String) {
  failure.sql_state
}
