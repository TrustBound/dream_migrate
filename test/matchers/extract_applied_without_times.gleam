import dream_migrate/database.{type AppliedMigration, AppliedMigration}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/list.{map}
import gleam/time/timestamp.{from_unix_seconds}

/// The applied migrations with the time each was applied set to
/// 1970-01-01, so that a test can compare the rest of each row.
pub fn extract_applied_without_times(
  result: MatchResult(List(AppliedMigration)),
) -> MatchResult(List(AppliedMigration)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(rows) -> MatchOk(map(rows, without_time))
  }
}

fn without_time(row: AppliedMigration) -> AppliedMigration {
  AppliedMigration(..row, applied_at: from_unix_seconds(0))
}
