import dream_errors.{type Error, get_cause}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The cause of a dream_errors error, read with `dream_errors.get_cause`.
/// Every error of Dream Errors 2.0.0 has a cause.
pub fn extract_cause(result: MatchResult(Error(cause))) -> MatchResult(cause) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(get_cause(error))
  }
}
