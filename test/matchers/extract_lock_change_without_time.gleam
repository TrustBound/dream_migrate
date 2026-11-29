import dream_migrate/report.{type Action, type LockChange, type Report}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/option.{type Option, map}

/// The lock change of a Report without its time: the action, who wrote it
/// and why, for a check that does not depend on when it was written.
pub fn extract_lock_change_without_time(
  result: MatchResult(Report),
) -> MatchResult(Option(#(Action, String, Option(String)))) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(report) -> MatchOk(map(report.down_lock, without_time))
  }
}

fn without_time(change: LockChange) -> #(Action, String, Option(String)) {
  #(change.action, change.by, change.reason)
}
