//// What PostgreSQL said, as the database facts that the core reads.

import dream_errors.{type Error}
import dream_migrate/error.{type DatabaseFailure, DatabaseFailure}
import dream_postgres/error.{
  type PostgresError, type ServerError, format_error, get_server_error,
} as _
import dream_postgres/sql_state.{sql_state_to_string}
import gleam/option.{None, Some}

/// The database failure of a dream_postgres error: the fields that the
/// server sent, if it sent any, and the whole error as one line.
pub fn postgres_error_to_database_failure(
  error: Error(PostgresError),
) -> DatabaseFailure {
  let described = format_error(error)
  case get_server_error(error) {
    Some(server) -> create_server_failure(server, described)
    None -> create_client_failure(described)
  }
}

fn create_server_failure(
  server: ServerError,
  described: String,
) -> DatabaseFailure {
  DatabaseFailure(
    sql_state: Some(sql_state_to_string(server.sql_state)),
    message: server.message,
    detail: server.detail,
    hint: server.hint,
    position: server.position,
    described:,
  )
}

fn create_client_failure(described: String) -> DatabaseFailure {
  DatabaseFailure(
    sql_state: None,
    message: described,
    detail: None,
    hint: None,
    position: None,
    described:,
  )
}
