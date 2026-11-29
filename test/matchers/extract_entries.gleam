import dream_migrate/status.{type Entry, type Status}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The entries of a status: each migration and repeatable file, in order.
pub fn extract_entries(
  result: MatchResult(Status),
) -> MatchResult(List(Entry)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(status) -> MatchOk(status.migrations)
  }
}
