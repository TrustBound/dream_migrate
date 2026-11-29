import dream_migrate/database.{type StepFailure, SectionFailed}
import dream_migrate/error.{type DatabaseFailure}
import dream_test/types.{
  type MatchResult, AssertionFailure, CustomMatcherFailure, MatchFailed, MatchOk,
}
import gleam/option.{Some}
import gleam/string.{inspect}

/// The database failure of a `SectionFailed`. Fails for any other failure.
pub fn be_section_failed(
  result: MatchResult(StepFailure),
) -> MatchResult(DatabaseFailure) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(SectionFailed(failure)) -> MatchOk(failure)
    MatchOk(other) -> other_failure(other)
  }
}

fn other_failure(other: StepFailure) -> MatchResult(a) {
  MatchFailed(AssertionFailure(
    operator: "be_section_failed",
    message: "Expected SectionFailed",
    payload: Some(CustomMatcherFailure(
      actual: inspect(other),
      description: "Another failure",
    )),
  ))
}
