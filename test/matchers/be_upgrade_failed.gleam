import dream_migrate/database.{type UpgradeFailure, UpgradeFailed}
import dream_migrate/error.{type DatabaseFailure}
import dream_test/types.{
  type MatchResult, AssertionFailure, CustomMatcherFailure, MatchFailed, MatchOk,
}
import gleam/option.{Some}
import gleam/string.{inspect}

/// The database failure of an `UpgradeFailed`. Fails for any other
/// failure.
pub fn be_upgrade_failed(
  result: MatchResult(UpgradeFailure),
) -> MatchResult(DatabaseFailure) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(UpgradeFailed(failure)) -> MatchOk(failure)
    MatchOk(other) -> other_failure(other)
  }
}

fn other_failure(other: UpgradeFailure) -> MatchResult(a) {
  MatchFailed(AssertionFailure(
    operator: "be_upgrade_failed",
    message: "Expected UpgradeFailed",
    payload: Some(CustomMatcherFailure(
      actual: inspect(other),
      description: "Another failure",
    )),
  ))
}
