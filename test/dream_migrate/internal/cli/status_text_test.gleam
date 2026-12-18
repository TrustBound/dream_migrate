//// Tests for the status as text.

import dream_migrate/internal/cli/status_text.{
  attention_lines, lock_change_line, status_lines,
}
import dream_migrate/report.{LockChange, LockDown, SharedTimestamp, UnlockDown}
import dream_migrate/status.{
  Applied, Changed, Entry, Failed, Locked, Migration, Missing, NeverLocked,
  Pending, Removed, Repeatable, Status, Unlocked,
}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/plan_inputs.{day_one, day_three, day_two}
import gleam/option.{None, Some}

pub fn tests() -> TestSuite {
  describe("the status as text", [
    group("a healthy database", [
      it("prints the counts and the down lock only", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "20260101090000-create_widgets",
                kind: Migration,
                state: Applied,
                applied_at: Some(day_three()),
                can_revert: True,
              ),
            ],
            blocked_by: None,
            down: Locked(by: "migrator", at: day_one(), reason: None),
          )

        // Act
        let lines = status_lines(found)

        // Assert
        lines
        |> should
        |> be_equal([
          "applied: 1, pending: 0, changed: 0, missing: 0, failed: 0",
          "down: locked (by migrator at 2026-01-01T09:00:00Z)",
        ])
        |> or_fail_with("Expected two lines")
      }),
      it("counts only migrations, not repeatable files", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "repeatable/1_widget_kinds",
                kind: Repeatable,
                state: Applied,
                applied_at: Some(day_three()),
                can_revert: False,
              ),
              Entry(
                name: "repeatable/2_widget_sizes",
                kind: Repeatable,
                state: Pending(out_of_order: False),
                applied_at: None,
                can_revert: False,
              ),
            ],
            blocked_by: None,
            down: NeverLocked,
          )

        // Act
        let lines = status_lines(found)

        // Assert
        lines
        |> should
        |> be_equal([
          "applied: 0, pending: 0, changed: 0, missing: 0, failed: 0",
          "down: unlocked",
        ])
        |> or_fail_with("Expected no counts and no pending repeatable file")
      }),
    ]),
    group("a database that needs attention", [
      it("lists what needs attention between the counts and the lock", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "20260101090000-create_widgets",
                kind: Migration,
                state: Missing,
                applied_at: Some(day_one()),
                can_revert: False,
              ),
              Entry(
                name: "20260102090000-add_widget_color",
                kind: Migration,
                state: Changed(applied_sha256: "aaaa", file_sha256: "1111"),
                applied_at: Some(day_two()),
                can_revert: True,
              ),
              Entry(
                name: "20260103090000-index_widget_color",
                kind: Migration,
                state: Pending(out_of_order: False),
                applied_at: None,
                can_revert: True,
              ),
              Entry(
                name: "repeatable/4_old_settings",
                kind: Repeatable,
                state: Removed,
                applied_at: Some(day_three()),
                can_revert: False,
              ),
            ],
            blocked_by: None,
            down: Locked(by: "migrator", at: day_one(), reason: None),
          )

        // Act
        let lines = status_lines(found)

        // Assert
        lines
        |> should
        |> be_equal([
          "applied: 2, pending: 1, changed: 1, missing: 1, failed: 0", "",
          "pending:", "  20260103090000-index_widget_color", "",
          "changed after it was applied:", "  20260102090000-add_widget_color",
          "    applied sha256 aaaa", "    file now       1111", "",
          "applied, but the file is missing:",
          "  20260101090000-create_widgets (applied at 2026-01-01T09:00:00Z)",
          "", "removed repeatable files:",
          "  repeatable/4_old_settings (last applied at 2026-01-03T09:00:00Z)",
          "", "blocked by: nothing",
          "down: locked (by migrator at 2026-01-01T09:00:00Z)",
        ])
        |> or_fail_with("Expected every section, then blocked by, then down")
      }),
      it("lists applied migrations that share a timestamp", fn() {
        // Arrange
        let found = Status(migrations: [], blocked_by: None, down: NeverLocked)
        let shared = [
          SharedTimestamp(created_at: day_one(), names: [
            "create_widgets", "create_widgets_copy",
          ]),
        ]

        // Act
        let lines = attention_lines(found, shared)

        // Assert
        lines
        |> should
        |> be_equal([
          "", "applied migrations that share a timestamp:",
          "  2026-01-01T09:00:00Z 20260101090000-create_widgets and 20260101090000-create_widgets_copy",
          "", "blocked by: nothing",
        ])
        |> or_fail_with("Expected the shared timestamp section")
      }),
      it("says which failed migration blocks runs", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "20260102090000-index_widget_parts",
                kind: Migration,
                state: Failed,
                applied_at: None,
                can_revert: True,
              ),
            ],
            blocked_by: Some("20260102090000-index_widget_parts"),
            down: NeverLocked,
          )

        // Act
        let lines = status_lines(found)

        // Assert
        lines
        |> should
        |> be_equal([
          "applied: 0, pending: 0, changed: 0, missing: 0, failed: 1", "",
          "blocked by: 20260102090000-index_widget_parts", "down: unlocked",
        ])
        |> or_fail_with("Expected the blocking migration")
      }),
      it("lists a removed file without a time when it has none", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "repeatable/4_old_settings",
                kind: Repeatable,
                state: Removed,
                applied_at: None,
                can_revert: False,
              ),
            ],
            blocked_by: None,
            down: NeverLocked,
          )

        // Act
        let lines = status_lines(found)

        // Assert
        lines
        |> should
        |> be_equal([
          "applied: 0, pending: 0, changed: 0, missing: 0, failed: 0", "",
          "removed repeatable files:", "  repeatable/4_old_settings", "",
          "blocked by: nothing", "down: unlocked",
        ])
        |> or_fail_with("Expected the removed file with no time")
      }),
    ]),
    group("the down lock", [
      it("says who unlocked down, when and why", fn() {
        // Arrange
        let found =
          Status(
            migrations: [],
            blocked_by: None,
            down: Unlocked(
              by: "dara",
              at: day_two(),
              reason: Some("staging copy of production"),
            ),
          )

        // Act
        let lines = status_lines(found)

        // Assert
        lines
        |> should
        |> be_equal([
          "applied: 0, pending: 0, changed: 0, missing: 0, failed: 0",
          "down: unlocked (by dara at 2026-01-02T09:00:00Z, reason \"staging copy of production\")",
        ])
        |> or_fail_with("Expected the unlock with its reason")
      }),
      it("prints the lock that a run wrote", fn() {
        // Arrange
        let change =
          LockChange(
            action: LockDown,
            by: "migrator",
            at: day_one(),
            reason: None,
          )

        // Act
        let line = lock_change_line(change)

        // Assert
        line
        |> should
        |> be_equal("down: locked (by migrator at 2026-01-01T09:00:00Z)")
        |> or_fail_with("Expected the lock line")
      }),
      it("prints the unlock that a run wrote, with its reason", fn() {
        // Arrange
        let change =
          LockChange(
            action: UnlockDown,
            by: "dara",
            at: day_two(),
            reason: Some("staging copy of production"),
          )

        // Act
        let line = lock_change_line(change)

        // Assert
        line
        |> should
        |> be_equal(
          "down: unlocked (by dara at 2026-01-02T09:00:00Z, reason \"staging copy of production\")",
        )
        |> or_fail_with("Expected the unlock line")
      }),
    ]),
  ])
}
