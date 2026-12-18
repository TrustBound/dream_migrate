import dream_migrate/error.{type MigrateError, type Reason}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The reason of a Dream Migrate error.
pub fn extract_reason(
  result: MatchResult(MigrateError),
) -> MatchResult(Reason) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(error.reason)
  }
}
