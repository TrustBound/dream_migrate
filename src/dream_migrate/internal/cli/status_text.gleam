//// The status as text: the counts, then only what needs attention, then
//// the down lock. Times are RFC 3339 in UTC, to the second.

import dream_migrate/internal/error/messages.{format_lock_by_text}
import dream_migrate/internal/migration/plan.{get_timestamp_digits}
import dream_migrate/internal/status/json.{format_time_text}
import dream_migrate/report.{type LockChange, type SharedTimestamp, LockDown}
import dream_migrate/status.{
  type DownLock, type Entry, type Status, Applied, Changed, Failed, Locked,
  Migration, Missing, NeverLocked, Pending, Removed, Unlocked,
}
import gleam/int.{to_string}
import gleam/list.{filter, flat_map, flatten, is_empty, length, map}
import gleam/option.{type Option, None, Some}
import gleam/string.{join}
import gleam/time/timestamp.{type Timestamp}

/// The lines of `status`: two lines when nothing needs attention.
pub fn format_status_lines(status: Status) -> List(String) {
  flatten([
    [format_full_counts_line(status)],
    format_attention_lines(status, []),
    [format_down_line(status.down)],
  ])
}

/// What needs attention, each section after a blank line, then what blocks
/// runs. Nothing when nothing needs attention. `shared_timestamps` are the
/// applied migrations that share a timestamp, which only a check finds.
pub fn format_attention_lines(
  status: Status,
  shared_timestamps: List(SharedTimestamp),
) -> List(String) {
  let sections =
    flatten([
      section(
        "pending:",
        flat_map(filter(status.migrations, is_pending), format_name_lines),
      ),
      section(
        "changed after it was applied:",
        flat_map(status.migrations, format_changed_lines),
      ),
      section(
        "applied, but the file is missing:",
        flat_map(status.migrations, format_missing_lines),
      ),
      section(
        "removed repeatable files:",
        flat_map(status.migrations, format_removed_lines),
      ),
      section(
        "applied migrations that share a timestamp:",
        map(shared_timestamps, format_shared_timestamp_line),
      ),
    ])
  flatten([
    sections,
    format_blocked_lines(status.blocked_by, is_empty(sections)),
  ])
}

/// `applied: 71, pending: 1`, for the result of a run.
pub fn format_counts_line(status: Status) -> String {
  "applied: "
  <> to_string(count(status, is_applied))
  <> ", pending: "
  <> to_string(count(status, is_pending))
}

/// `down: locked (by migrator at 2026-12-01T09:14:03Z)`, or unlocked.
pub fn format_down_line(down: DownLock) -> String {
  case down {
    Locked(by:, at:, reason:) ->
      "down: locked " <> format_lock_by_text(by, at, reason)
    Unlocked(by:, at:, reason:) ->
      "down: unlocked " <> format_lock_by_text(by, at, reason)
    NeverLocked -> "down: unlocked"
  }
}

/// The line of a lock or unlock row that a run wrote.
pub fn format_lock_change_line(change: LockChange) -> String {
  case change.action {
    LockDown ->
      "down: locked "
      <> format_lock_by_text(change.by, change.at, change.reason)
    _ ->
      "down: unlocked "
      <> format_lock_by_text(change.by, change.at, change.reason)
  }
}

fn format_full_counts_line(status: Status) -> String {
  format_counts_line(status)
  <> ", changed: "
  <> to_string(count(status, is_changed))
  <> ", missing: "
  <> to_string(count(status, is_missing))
  <> ", failed: "
  <> to_string(count(status, is_failed))
}

/// The count of migrations, not repeatable files, that `is` holds for.
fn count(status: Status, is: fn(Entry) -> Bool) -> Int {
  status.migrations
  |> filter(is_migration)
  |> filter(is)
  |> length
}

fn is_migration(entry: Entry) -> Bool {
  entry.kind == Migration
}

/// Applied includes a changed file and a missing file.
fn is_applied(entry: Entry) -> Bool {
  case entry.state {
    Applied | Changed(..) | Missing -> True
    Pending(..) | Failed | Removed -> False
  }
}

fn is_pending(entry: Entry) -> Bool {
  case entry.kind, entry.state {
    Migration, Pending(..) -> True
    _, _ -> False
  }
}

fn is_changed(entry: Entry) -> Bool {
  case entry.state {
    Changed(..) -> True
    _ -> False
  }
}

fn is_missing(entry: Entry) -> Bool {
  entry.state == Missing
}

fn is_failed(entry: Entry) -> Bool {
  entry.state == Failed
}

/// A blank line, the title and the lines of a section, or nothing when
/// the section has no lines.
fn section(title: String, lines: List(String)) -> List(String) {
  case lines {
    [] -> []
    _ -> ["", title, ..lines]
  }
}

fn format_name_lines(entry: Entry) -> List(String) {
  ["  " <> entry.name]
}

fn format_changed_lines(entry: Entry) -> List(String) {
  case entry.state {
    Changed(applied_sha256:, file_sha256:) -> [
      "  " <> entry.name,
      "    applied sha256 " <> applied_sha256,
      "    file now       " <> file_sha256,
    ]
    _ -> []
  }
}

fn format_missing_lines(entry: Entry) -> List(String) {
  case entry.state {
    Missing -> [
      "  "
      <> entry.name
      <> format_applied_at_text("applied at", entry.applied_at),
    ]
    _ -> []
  }
}

fn format_removed_lines(entry: Entry) -> List(String) {
  case entry.state {
    Removed -> [
      "  "
      <> entry.name
      <> format_applied_at_text("last applied at", entry.applied_at),
    ]
    _ -> []
  }
}

/// `  2025-12-08T01:19:13Z 20251208011913-initial_schema and ...`.
fn format_shared_timestamp_line(shared: SharedTimestamp) -> String {
  "  "
  <> format_time_text(shared.created_at)
  <> " "
  <> join(
    map(shared.names, format_name_with_timestamp(_, shared.created_at)),
    " and ",
  )
}

fn format_name_with_timestamp(name: String, created_at: Timestamp) -> String {
  get_timestamp_digits(created_at) <> "-" <> name
}

fn format_applied_at_text(
  label: String,
  applied_at: Option(Timestamp),
) -> String {
  case applied_at {
    Some(time) -> " (" <> label <> " " <> format_time_text(time) <> ")"
    None -> ""
  }
}

/// `blocked by:` only when something needs attention.
fn format_blocked_lines(
  blocked_by: Option(String),
  nothing_else: Bool,
) -> List(String) {
  case blocked_by, nothing_else {
    None, True -> []
    None, False -> ["", "blocked by: nothing"]
    Some(migration), _ -> ["", "blocked by: " <> migration]
  }
}
