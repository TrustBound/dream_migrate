import dream_errors.{type Error}
import dream_postgres/error.{type PostgresError, get_sql_state}
import dream_postgres/sql_state.{sql_state_to_string}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/option.{type Option, map}

/// Read the SQLSTATE from a statement issued directly against the test database.
pub fn extract_postgres_state(
  result: MatchResult(Error(PostgresError)),
) -> MatchResult(Option(String)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(map(get_sql_state(error), sql_state_to_string))
  }
}
