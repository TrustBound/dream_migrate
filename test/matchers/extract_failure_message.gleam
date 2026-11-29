import dream_migrate/error.{type DatabaseFailure}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The message of a database failure.
pub fn extract_message(
  result: MatchResult(DatabaseFailure),
) -> MatchResult(String) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(failure) -> MatchOk(failure.message)
  }
}
