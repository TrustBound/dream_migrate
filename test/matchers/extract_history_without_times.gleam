import dream_migrate/database.{type HistoryRow, HistoryRow}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/list.{map}
import gleam/option.{map as map_option}
import gleam/time/timestamp.{type Timestamp, from_unix_seconds}

/// The history rows with every time set to 1970-01-01, so that a test
/// can compare the rest of each row. A finished row keeps a finish time.
pub fn extract_history_without_times(
  result: MatchResult(List(HistoryRow)),
) -> MatchResult(List(HistoryRow)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(rows) -> MatchOk(map(rows, without_times))
  }
}

fn without_times(row: HistoryRow) -> HistoryRow {
  HistoryRow(
    ..row,
    started_at: from_unix_seconds(0),
    finished_at: map_option(row.finished_at, to_epoch),
  )
}

fn to_epoch(_time: Timestamp) -> Timestamp {
  from_unix_seconds(0)
}
