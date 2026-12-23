//// Tests for the status as text.

import dream_migrate/database.{AppliedMigration, HistoryRow}
import dream_migrate/settings.{settings}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/cli_rows.{failed_row, lock_row, removed_row, unlock_row}
import fixtures/plan_inputs.{
  Folder, Migration, Repeatable, add_widget_color, applied_row, create_widgets,
  day_one, day_three, history_row, widget_kinds,
}
import fixtures/sql_files.{write_files}
import fixtures/terminal.{Finished, Snapshot, observe}
import gleam/option.{None, Some}

pub fn tests() -> TestSuite {
  describe("the status as text", [
    group("a healthy database", [
      it("prints the counts and the down lock only", fn() {
        // Arrange
        let options = write_files(Folder([create_widgets()], []), settings())
        let source = Snapshot([applied_row(create_widgets())], [lock_row()])
        // Act
        let finished = observe(["status"], options, source)
        // Assert
        let assert Finished(lines, [], 0) = finished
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
        let options =
          write_files(
            Folder([], [
              widget_kinds(),
              Repeatable(..widget_kinds(), number: 2, name: "2_widget_sizes"),
            ]),
            settings(),
          )
        let source =
          Snapshot([], [
            HistoryRow(
              ..history_row(),
              migration: Some("repeatable/1_widget_kinds"),
              sha256: Some(widget_kinds().sha256),
            ),
          ])
        // Act
        let finished = observe(["status"], options, source)
        // Assert
        let assert Finished(lines, [], 0) = finished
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
        let options =
          write_files(
            Folder(
              [
                add_widget_color(),
                Migration(
                  ..create_widgets(),
                  name_with_timestamp: "20260103090000-index_widget_color",
                  created_at: day_three(),
                ),
              ],
              [],
            ),
            settings(),
          )
        let source =
          Snapshot(
            [
              AppliedMigration(
                ..applied_row(create_widgets()),
                applied_at: day_one(),
              ),
              AppliedMigration(
                ..applied_row(add_widget_color()),
                sha256: "aaaa",
              ),
            ],
            [removed_row(), lock_row()],
          )
        // Act
        let finished = observe(["status"], options, source)
        // Assert
        let assert Finished(lines, [], 0) = finished
        lines
        |> should
        |> be_equal([
          "applied: 2, pending: 1, changed: 1, missing: 1, failed: 0", "",
          "pending:", "  20260103090000-index_widget_color", "",
          "changed after it was applied:", "  20260102090000-add_widget_color",
          "    applied sha256 aaaa",
          "    file now       c3ffe34260e03fe770872d9a6588da08bb8ef9dec7377b32e9460e8d26dc3743",
          "", "applied, but the file is missing:",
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
        let options = write_files(Folder([create_widgets()], []), settings())
        let source =
          Snapshot(
            [
              applied_row(create_widgets()),
              AppliedMigration(
                ..applied_row(create_widgets()),
                name: "create_widgets_copy",
              ),
            ],
            [],
          )
        // Act
        let finished = observe(["validate"], options, source)
        // Assert
        let assert Finished(lines, [], 1) = finished
        lines
        |> should
        |> be_equal([
          "applied migrations that share a timestamp:",
          "  2026-01-01T09:00:00Z 20260101090000-create_widgets and 20260101090000-create_widgets_copy",
          "", "blocked by: nothing",
        ])
        |> or_fail_with("Expected the shared timestamp section")
      }),
      it("says which failed migration blocks runs", fn() {
        // Arrange
        let options =
          write_files(
            Folder(
              [
                Migration(
                  ..create_widgets(),
                  name_with_timestamp: "20260102090000-index_widget_parts",
                ),
              ],
              [],
            ),
            settings(),
          )
        let source =
          Snapshot([], [failed_row("20260102090000-index_widget_parts")])
        // Act
        let finished = observe(["status"], options, source)
        // Assert
        let assert Finished(lines, [], 0) = finished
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
        let options = write_files(Folder([], []), settings())
        let source =
          Snapshot([], [HistoryRow(..removed_row(), finished_at: None)])
        // Act
        let finished = observe(["status"], options, source)
        // Assert
        let assert Finished(lines, [], 0) = finished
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
        let options = write_files(Folder([], []), settings())
        let source = Snapshot([], [unlock_row()])
        // Act
        let finished = observe(["status"], options, source)
        // Assert
        let assert Finished(lines, [], 0) = finished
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
        let options = write_files(Folder([], []), settings())
        let source = Snapshot([], [])
        // Act
        let finished = observe(["lock-down"], options, source)
        // Assert
        let assert Finished([line], [], 0) = finished
        line
        |> should
        |> be_equal("down: locked (by migrator at 2026-01-01T09:00:00Z)")
        |> or_fail_with("Expected the lock line")
      }),
      it("prints the unlock that a run wrote, with its reason", fn() {
        // Arrange
        let options = write_files(Folder([], []), settings())
        let source = Snapshot([], [lock_row()])
        // Act
        let finished =
          observe(
            ["unlock-down", "--reason", "staging copy of production"],
            options,
            source,
          )
        // Assert
        let assert Finished([line], [], 0) = finished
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
