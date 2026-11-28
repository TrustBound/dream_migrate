import dream_errors.{type Error}
import dream_migrate/error.{
  type DatabaseFailure, type MigrateError, database_failure,
}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/option.{type Option}

/// What the database said, read with `database_failure`.
pub fn extract_database_failure(
  result: MatchResult(Error(MigrateError)),
) -> MatchResult(Option(DatabaseFailure)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(database_failure(error))
  }
}
