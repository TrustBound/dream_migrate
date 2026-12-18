import dream_migrate/database.{type StepFailure, BookkeepingFailed}
import dream_migrate/error.{type DatabaseFailure}
import dream_test/types.{
  type MatchResult, AssertionFailure, CustomMatcherFailure, MatchFailed, MatchOk,
}
import gleam/option.{Some}
import gleam/string.{inspect}

/// The database failure of a `BookkeepingFailed`. Fails for any other failure.
pub fn be_bookkeeping_failed(
  result: MatchResult(StepFailure),
) -> MatchResult(DatabaseFailure) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(BookkeepingFailed(failure)) -> MatchOk(failure)
    MatchOk(other) -> other_failure(other)
  }
}

fn other_failure(other: StepFailure) -> MatchResult(a) {
  MatchFailed(AssertionFailure(
    operator: "be_bookkeeping_failed",
    message: "Expected BookkeepingFailed",
    payload: Some(CustomMatcherFailure(
      actual: inspect(other),
      description: "Another failure",
    )),
  ))
}
