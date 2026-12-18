import dream_errors.{type Error, get_message}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The message of a dream_errors error, read with `dream_errors.get_message`.
pub fn extract_message(
  result: MatchResult(Error(cause)),
) -> MatchResult(String) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(get_message(error))
  }
}
