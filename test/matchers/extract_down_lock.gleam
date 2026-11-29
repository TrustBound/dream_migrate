import dream_migrate/status.{type DownLock, type Status}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The down lock of a status.
pub fn extract_down_lock(result: MatchResult(Status)) -> MatchResult(DownLock) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(status) -> MatchOk(status.down)
  }
}
