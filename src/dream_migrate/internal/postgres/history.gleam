//// The rows of `_migration_history`: read them, start a run, write a
//// lock row, close a run.

import dream_migrate/database.{
  type HistoryRow, type LockRow, type NewRun, type RunEnd, HistoryRow, LockRow,
}
import dream_migrate/error.{type DatabaseFailure, DatabaseFailure}
import dream_migrate/internal/postgres/failure.{
  postgres_error_to_database_failure,
}
import dream_migrate/internal/postgres/table.{load_table_presence}
import dream_migrate/report.{
  type Action, type Outcome, Applied, Down, Failed, LockDown, Repair, RolledBack,
  Running, UnlockDown, Up,
}
import dream_postgres/codec.{
  type Codec, bool, custom, int, nullable, text, timestamp_with_time_zone,
}
import dream_postgres/pool.{type Connection}
import dream_postgres/query.{affected, all, one, parameter, query}
import dream_postgres/row.{column, row, single}
import gleam/int.{to_string}
import gleam/option.{type Option, None, map, then}
import gleam/result.{map_error, try}

/// The history, in id order. A database with no history table yet has
/// no history.
pub fn load_history(
  connection: Connection,
) -> Result(List(HistoryRow), DatabaseFailure) {
  use exists <- try(load_table_presence("_migration_history", connection))
  case exists {
    True -> load_history_rows(connection)
    False -> Ok([])
  }
}

/// Inserts a history row and gives its id. A row that is not running is
/// closed at once.
pub fn start_run(
  run: NewRun,
  connection: Connection,
) -> Result(Int, DatabaseFailure) {
  query(
    "INSERT INTO _migration_history (action, migration, sha256, outcome, reason, repairs, out_of_order, newest_applied, accepted_changed_file, finished_at) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, CASE WHEN $4 = 'running' THEN NULL ELSE now() END) RETURNING id",
  )
  |> parameter(action_codec(), run.action)
  |> parameter(nullable(text), run.migration)
  |> parameter(nullable(text), run.sha256)
  |> parameter(outcome_codec(), run.outcome)
  |> parameter(nullable(text), run.reason)
  |> parameter(nullable(int), run.repairs)
  |> parameter(bool, run.out_of_order)
  |> parameter(nullable(text), run.newest_applied)
  |> parameter(bool, run.accepted_changed_file)
  |> one(single(int), connection)
  |> map_error(postgres_error_to_database_failure)
}

/// Inserts a closed lock or unlock row, then gives who wrote it and when.
pub fn save_lock_row(
  action: Action,
  reason: Option(String),
  connection: Connection,
) -> Result(LockRow, DatabaseFailure) {
  query(
    "INSERT INTO _migration_history (action, outcome, reason, finished_at) VALUES ($1, 'applied', $2, now()) RETURNING done_by, started_at",
  )
  |> parameter(action_codec(), action)
  |> parameter(nullable(text), reason)
  |> one(lock_row_reader(), connection)
  |> map_error(postgres_error_to_database_failure)
}

/// Closes the running history row of `end.id`, once.
pub fn stop_run(
  end: RunEnd,
  connection: Connection,
) -> Result(Nil, DatabaseFailure) {
  use count <- try(
    query(
      "UPDATE _migration_history SET outcome = $2, finished_at = now(), sql_state = $3, error = $4, settled_by_next_run = $5 WHERE id = $1",
    )
    |> parameter(int, end.id)
    |> parameter(outcome_codec(), end.outcome)
    |> parameter(nullable(text), then(end.failure, get_failure_sql_state))
    |> parameter(nullable(text), map(end.failure, format_failure_message))
    |> parameter(bool, end.settled_by_next_run)
    |> affected(connection)
    |> map_error(postgres_error_to_database_failure),
  )
  case count {
    1 -> Ok(Nil)
    _ -> Error(handle_missing_run(end.id))
  }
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

/// Outcomes as the history table stores them.
pub fn outcome_codec() -> Codec(Outcome) {
  custom(
    type_name: "text",
    to_text: outcome_to_string,
    from_text: parse_outcome,
    placeholder: Running,
  )
}

fn load_history_rows(
  connection: Connection,
) -> Result(List(HistoryRow), DatabaseFailure) {
  query(
    "SELECT id, action, migration, sha256, started_at, finished_at, done_by, outcome, sql_state, error, reason, repairs, out_of_order, newest_applied, accepted_changed_file, settled_by_next_run FROM _migration_history ORDER BY id",
  )
  |> all(history_reader(), connection)
  |> map_error(postgres_error_to_database_failure)
}

fn lock_row_reader() {
  use done_by <- column(text)
  use started_at <- column(timestamp_with_time_zone)
  row(LockRow(done_by:, started_at:))
}

fn get_failure_sql_state(failure: DatabaseFailure) -> Option(String) {
  failure.sql_state
}

fn format_failure_message(failure: DatabaseFailure) -> String {
  failure.message
}

fn handle_missing_run(id: Int) -> DatabaseFailure {
  let message = "no history row with the id " <> to_string(id)
  DatabaseFailure(
    sql_state: None,
    message:,
    detail: None,
    hint: None,
    position: None,
    described: message,
  )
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
