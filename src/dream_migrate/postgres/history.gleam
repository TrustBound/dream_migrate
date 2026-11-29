//// The rows of `_migration_history`.

import dream_migrate/database.{type HistoryRow, HistoryRow}
import dream_migrate/error.{type DatabaseFailure}
import dream_migrate/postgres/failure.{postgres_error_to_database_failure}
import dream_migrate/postgres/table.{table_exists}
import dream_migrate/report.{
  type Action, type Outcome, Applied, Down, Failed, LockDown, Repair, RolledBack,
  Running, UnlockDown, Up,
}
import dream_postgres/codec.{
  type Codec, bool, custom, int, nullable, text, timestamp_with_time_zone,
}
import dream_postgres/pool.{type Connection}
import dream_postgres/query.{all, query}
import dream_postgres/row.{column, row}
import gleam/result.{map_error, try}

/// The history, in id order. A database with no history table yet has
/// no history.
pub fn read_history(
  connection: Connection,
) -> Result(List(HistoryRow), DatabaseFailure) {
  use exists <- try(table_exists("_migration_history", connection))
  case exists {
    True -> read_history_rows(connection)
    False -> Ok([])
  }
}

fn read_history_rows(
  connection: Connection,
) -> Result(List(HistoryRow), DatabaseFailure) {
  query(
    "SELECT id, action, migration, sha256, started_at, finished_at, done_by, outcome, sql_state, error, reason, repairs, out_of_order, newest_applied, accepted_changed_file, settled_by_next_run FROM _migration_history ORDER BY id",
  )
  |> all(history_reader(), connection)
  |> map_error(postgres_error_to_database_failure)
}

fn history_reader() {
  use id <- column(int)
  use action <- column(action_codec())
  use migration <- column(nullable(text))
  use sha256 <- column(nullable(text))
  use started_at <- column(timestamp_with_time_zone)
  use finished_at <- column(nullable(timestamp_with_time_zone))
  use done_by <- column(text)
  use outcome <- column(outcome_codec())
  use sql_state <- column(nullable(text))
  use error <- column(nullable(text))
  use reason <- column(nullable(text))
  use repairs <- column(nullable(int))
  use out_of_order <- column(bool)
  use newest_applied <- column(nullable(text))
  use accepted_changed_file <- column(bool)
  use settled_by_next_run <- column(bool)
  row(HistoryRow(
    id:,
    action:,
    migration:,
    sha256:,
    started_at:,
    finished_at:,
    done_by:,
    outcome:,
    sql_state:,
    error:,
    reason:,
    repairs:,
    out_of_order:,
    newest_applied:,
    accepted_changed_file:,
    settled_by_next_run:,
  ))
}

/// Actions as the history table stores them.
pub fn action_codec() -> Codec(Action) {
  custom(
    type_name: "text",
    to_text: action_to_string,
    from_text: parse_action,
    placeholder: Up,
  )
}

fn action_to_string(action: Action) -> String {
  case action {
    Up -> "up"
    Down -> "down"
    Repair -> "repair"
    LockDown -> "lock_down"
    UnlockDown -> "unlock_down"
  }
}

fn parse_action(text: String) -> Result(Action, String) {
  case text {
    "up" -> Ok(Up)
    "down" -> Ok(Down)
    "repair" -> Ok(Repair)
    "lock_down" -> Ok(LockDown)
    "unlock_down" -> Ok(UnlockDown)
    _ -> Error("not a history action: " <> text)
  }
}

/// Outcomes as the history table stores them.
pub fn outcome_codec() -> Codec(Outcome) {
  custom(
    type_name: "text",
    to_text: outcome_to_string,
    from_text: parse_outcome,
    placeholder: Running,
  )
}

fn outcome_to_string(outcome: Outcome) -> String {
  case outcome {
    Running -> "running"
    Applied -> "applied"
    RolledBack -> "rolled_back"
    Failed -> "failed"
  }
}

fn parse_outcome(text: String) -> Result(Outcome, String) {
  case text {
    "running" -> Ok(Running)
    "applied" -> Ok(Applied)
    "rolled_back" -> Ok(RolledBack)
    "failed" -> Ok(Failed)
    _ -> Error("not a history outcome: " <> text)
  }
}
