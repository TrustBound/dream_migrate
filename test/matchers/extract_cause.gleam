import dream_errors.{type Error, cause}
import dream_test/types.{
  type MatchResult, AssertionFailure, CustomMatcherFailure, MatchFailed, MatchOk,
}
import gleam/option.{type Option, None, Some}
import gleam/string.{inspect}

/// The cause of a dream_errors error, read with `dream_errors.cause`.
/// Fails for an error that has no cause.
pub fn extract_cause(result: MatchResult(Error(cause))) -> MatchResult(cause) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> cause_of(error, cause(error))
  }
}

fn cause_of(error: Error(cause), found: Option(cause)) -> MatchResult(cause) {
  case found {
    Some(value) -> MatchOk(value)
    None ->
      MatchFailed(AssertionFailure(
        operator: "extract_cause",
        message: "Expected an error with a cause",
        payload: Some(CustomMatcherFailure(
          actual: inspect(error),
          description: "The error has no cause",
        )),
      ))
  }
}
