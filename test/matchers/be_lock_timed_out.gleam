import dream_migrate/database.{type LockedConnectionFailure, LockTimedOut}
import dream_migrate/error.{type DatabaseFailure}
import dream_test/types.{
  type MatchResult, AssertionFailure, CustomMatcherFailure, MatchFailed, MatchOk,
}
import gleam/option.{Some}
import gleam/string.{inspect}

/// The database failure of a `LockTimedOut`. Fails for any other failure.
pub fn be_lock_timed_out(
  result: MatchResult(LockedConnectionFailure),
) -> MatchResult(DatabaseFailure) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(LockTimedOut(failure)) -> MatchOk(failure)
    MatchOk(other) -> other_failure(other)
  }
}

fn other_failure(other: LockedConnectionFailure) -> MatchResult(a) {
  MatchFailed(AssertionFailure(
    operator: "be_lock_timed_out",
    message: "Expected LockTimedOut",
    payload: Some(CustomMatcherFailure(
      actual: inspect(other),
      description: "Another failure",
    )),
  ))
}
