import dream_migrate/database.{type LockRow}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}

/// The database role that wrote a lock or unlock row.
pub fn extract_done_by(result: MatchResult(LockRow)) -> MatchResult(String) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(lock_row) -> MatchOk(lock_row.done_by)
  }
}
