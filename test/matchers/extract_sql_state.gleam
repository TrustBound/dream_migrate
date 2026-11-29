import dream_migrate/error.{type DatabaseFailure}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/option.{type Option}

/// The SQLSTATE of a database failure.
pub fn extract_sql_state(
  result: MatchResult(DatabaseFailure),
) -> MatchResult(Option(String)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(failure) -> MatchOk(failure.sql_state)
  }
}
