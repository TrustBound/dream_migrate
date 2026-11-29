//// The status as text: the counts, then only what needs attention, then
//// the down lock. Times are RFC 3339 in UTC, to the second.

import dream_migrate/migration/plan.{timestamp_digits}
import dream_migrate/report.{type LockChange, type SharedTimestamp, LockDown}
import dream_migrate/status.{
  type DownLock, type Entry, type Status, Applied, Changed, Failed, Locked,
  Migration, Missing, NeverLocked, Pending, Removed, Unlocked,
}
import dream_migrate/status/json.{time_text}
import gleam/int.{to_string}
import gleam/list.{filter, flat_map, flatten, is_empty, length, map}
import gleam/option.{type Option, None, Some}
import gleam/string.{join}
import gleam/time/timestamp.{type Timestamp}

/// The lines of `status`: two lines when nothing needs attention.
pub fn status_lines(status: Status) -> List(String) {
  flatten([
    [full_counts_line(status)],
    attention_lines(status, []),
    [down_line(status.down)],
  ])
}

/// What needs attention, each section after a blank line, then what blocks
/// runs. Nothing when nothing needs attention. `shared_timestamps` are the
/// applied migrations that share a timestamp, which only a check finds.
pub fn attention_lines(
  status: Status,
  shared_timestamps: List(SharedTimestamp),
) -> List(String) {
  let sections =
    flatten([
      section(
        "pending:",
        flat_map(filter(status.migrations, is_pending), name_lines),
      ),
      section(
        "changed after it was applied:",
        flat_map(status.migrations, changed_lines),
      ),
      section(
        "applied, but the file is missing:",
        flat_map(status.migrations, missing_lines),
      ),
      section(
        "removed repeatable files:",
        flat_map(status.migrations, removed_lines),
      ),
      section(
        "applied migrations that share a timestamp:",
        map(shared_timestamps, shared_timestamp_line),
      ),
    ])
  flatten([sections, blocked_lines(status.blocked_by, is_empty(sections))])
}

/// `applied: 71, pending: 1`, for the result of a run.
pub fn counts_line(status: Status) -> String {
  "applied: "
  <> to_string(count(status, is_applied))
  <> ", pending: "
  <> to_string(count(status, is_pending))
}

fn full_counts_line(status: Status) -> String {
  counts_line(status)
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

fn name_lines(entry: Entry) -> List(String) {
  ["  " <> entry.name]
}

fn changed_lines(entry: Entry) -> List(String) {
  case entry.state {
    Changed(applied_sha256:, file_sha256:) -> [
      "  " <> entry.name,
      "    applied sha256 " <> applied_sha256,
      "    file now       " <> file_sha256,
    ]
    _ -> []
  }
}

fn missing_lines(entry: Entry) -> List(String) {
  case entry.state {
    Missing -> [
      "  " <> entry.name <> applied_at_text("applied at", entry.applied_at),
    ]
    _ -> []
  }
}

fn removed_lines(entry: Entry) -> List(String) {
  case entry.state {
    Removed -> [
      "  " <> entry.name <> applied_at_text("last applied at", entry.applied_at),
    ]
    _ -> []
  }
}

/// `  2025-12-08T01:19:13Z 20251208011913-initial_schema and ...`.
fn shared_timestamp_line(shared: SharedTimestamp) -> String {
  "  "
  <> time_text(shared.created_at)
  <> " "
  <> join(map(shared.names, name_with_timestamp(_, shared.created_at)), " and ")
}

fn name_with_timestamp(name: String, created_at: Timestamp) -> String {
  timestamp_digits(created_at) <> "-" <> name
}

fn applied_at_text(label: String, applied_at: Option(Timestamp)) -> String {
  case applied_at {
    Some(time) -> " (" <> label <> " " <> time_text(time) <> ")"
    None -> ""
  }
}

/// `blocked by:` only when something needs attention.
fn blocked_lines(
  blocked_by: Option(String),
  nothing_else: Bool,
) -> List(String) {
  case blocked_by, nothing_else {
    None, True -> []
    None, False -> ["", "blocked by: nothing"]
    Some(migration), _ -> ["", "blocked by: " <> migration]
  }
}

/// `down: locked (by migrator at 2026-12-01T09:14:03Z)`, or unlocked.
pub fn down_line(down: DownLock) -> String {
  case down {
    Locked(by:, at:, reason:) -> "down: locked " <> by_text(by, at, reason)
    Unlocked(by:, at:, reason:) -> "down: unlocked " <> by_text(by, at, reason)
    NeverLocked -> "down: unlocked"
  }
}

/// The line of a lock or unlock row that a run wrote.
pub fn lock_change_line(change: LockChange) -> String {
  case change.action {
    LockDown -> "down: locked " <> by_text(change.by, change.at, change.reason)
    _ -> "down: unlocked " <> by_text(change.by, change.at, change.reason)
  }
}

fn by_text(by: String, at: Timestamp, reason: Option(String)) -> String {
  "(by " <> by <> " at " <> time_text(at) <> reason_text(reason) <> ")"
}

fn reason_text(reason: Option(String)) -> String {
  case reason {
    Some(reason) -> ", reason: " <> reason
    None -> ""
  }
}
