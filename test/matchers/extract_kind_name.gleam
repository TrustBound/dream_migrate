import dream_errors.{type Error, kind_name}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The kind of a dream_errors error, read with `dream_errors.kind_name`.
pub fn extract_kind_name(
  result: MatchResult(Error(cause)),
) -> MatchResult(String) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(kind_name(error))
  }
}
