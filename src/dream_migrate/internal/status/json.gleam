//// The JSON of a status, for the status command. Times are UTC, to the
//// second, for example `2026-01-03T09:00:00Z`.

import dream_migrate/status.{
  type DownLock, type Entry, type Kind, type State, type Status, Applied,
  Changed, Failed, Locked, Migration, Missing, NeverLocked, Pending, Removed,
  Repeatable, Unlocked,
}
import gleam/json.{
  type Json, array, bool, null, nullable, object, string, to_string,
}
import gleam/list.{flatten}
import gleam/option.{type Option}
import gleam/time/calendar.{utc_offset}
import gleam/time/timestamp.{
  type Timestamp, from_unix_seconds, to_rfc3339, to_unix_seconds_and_nanoseconds,
}

/// The status as one JSON document.
pub fn status_to_json(status: Status) -> String {
  object([
    #("migrations", array(status.migrations, entry_json)),
    #("blocked_by", nullable(status.blocked_by, string)),
    #("down", down_lock_json(status.down)),
  ])
  |> to_string
}

/// A time as RFC 3339 in UTC, to the second, for example
/// `2026-01-03T09:00:00Z`.
pub fn format_time_text(time: Timestamp) -> String {
  let #(seconds, _nanoseconds) = to_unix_seconds_and_nanoseconds(time)
  to_rfc3339(from_unix_seconds(seconds), utc_offset)
}

fn entry_json(entry: Entry) -> Json {
  flatten([
    [
      #("name", string(entry.name)),
      #("kind", string(get_kind_name(entry.kind))),
      #("state", string(get_state_name(entry.state))),
      #("applied_at", nullable(entry.applied_at, time_json)),
    ],
    get_state_fields(entry.state),
    [#("can_revert", bool(entry.can_revert))],
  ])
  |> object
}

fn get_kind_name(kind: Kind) -> String {
  case kind {
    Migration -> "migration"
    Repeatable -> "repeatable"
  }
}

fn get_state_name(state: State) -> String {
  case state {
    Applied -> "applied"
    Pending(..) -> "pending"
    Changed(..) -> "changed"
    Failed -> "failed"
    Missing -> "missing"
    Removed -> "removed"
  }
}

fn get_state_fields(state: State) -> List(#(String, Json)) {
  case state {
    Changed(applied_sha256:, file_sha256:) -> [
      #("applied_sha256", string(applied_sha256)),
      #("file_sha256", string(file_sha256)),
    ]
    Pending(out_of_order:) -> [#("out_of_order", bool(out_of_order))]
    Applied | Failed | Missing | Removed -> []
  }
}

fn down_lock_json(down_lock: DownLock) -> Json {
  case down_lock {
    NeverLocked ->
      object([
        #("locked", bool(False)),
        #("by", null()),
        #("at", null()),
        #("reason", null()),
      ])
    Locked(by:, at:, reason:) -> lock_change_json(True, by, #(at, reason))
    Unlocked(by:, at:, reason:) -> lock_change_json(False, by, #(at, reason))
  }
}

fn lock_change_json(
  locked: Bool,
  by: String,
  when_and_why: #(Timestamp, Option(String)),
) -> Json {
  let #(at, reason) = when_and_why
  object([
    #("locked", bool(locked)),
    #("by", string(by)),
    #("at", time_json(at)),
    #("reason", nullable(reason, string)),
  ])
}

fn time_json(time: Timestamp) -> Json {
  string(format_time_text(time))
}
