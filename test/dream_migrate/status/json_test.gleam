//// Tests for the JSON of a status.

import dream_migrate/database.{AppliedMigration}
import dream_migrate/settings.{settings}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/cli_rows.{failed_row, lock_row, removed_row, unlock_row}
import fixtures/plan_inputs.{Folder, applied_row, create_widgets, widget_kinds}
import fixtures/sql_files.{write_files}
import fixtures/terminal.{Finished, Snapshot, observe}

pub fn tests() -> TestSuite {
  describe("the JSON of a status", [
    group("each state and the down lock", [
      it("writes an applied migration and an unlocked database", fn() {
        // Arrange
        let options = write_files(Folder([create_widgets()], []), settings())
        let source = Snapshot([applied_row(create_widgets())], [])
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"applied\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"can_revert\":true}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of an applied migration")
      }),
      it("writes both hashes of a changed migration", fn() {
        // Arrange
        let options = write_files(Folder([create_widgets()], []), settings())
        let source =
          Snapshot(
            [AppliedMigration(..applied_row(create_widgets()), sha256: "aaaa")],
            [],
          )
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"changed\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"applied_sha256\":\"aaaa\",\"file_sha256\":\"261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35\",\"can_revert\":true}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a changed migration")
      }),
      it("writes a pending repeatable file and what blocks runs", fn() {
        // Arrange
        let options = write_files(Folder([], [widget_kinds()]), settings())
        let source =
          Snapshot([], [failed_row("20260102090000-index_widget_parts")])
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"repeatable/1_widget_kinds\",\"kind\":\"repeatable\",\"state\":\"pending\",\"applied_at\":null,\"out_of_order\":false,\"can_revert\":false}],\"blocked_by\":\"20260102090000-index_widget_parts\",\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a pending repeatable file")
      }),
      it("writes a failed migration", fn() {
        // Arrange
        let options = write_files(Folder([create_widgets()], []), settings())
        let source = Snapshot([], [failed_row("20260101090000-create_widgets")])
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"failed\",\"applied_at\":null,\"can_revert\":true}],\"blocked_by\":\"20260101090000-create_widgets\",\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a failed migration")
      }),
      it("writes a missing migration", fn() {
        // Arrange
        let options = write_files(Folder([], []), settings())
        let source = Snapshot([applied_row(create_widgets())], [])
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"missing\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"can_revert\":false}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a missing migration")
      }),
      it("writes a removed repeatable file", fn() {
        // Arrange
        let options = write_files(Folder([], []), settings())
        let source = Snapshot([], [removed_row()])
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"repeatable/4_old_settings\",\"kind\":\"repeatable\",\"state\":\"removed\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"can_revert\":false}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a removed repeatable file")
      }),
      it("writes who locked down, when and why", fn() {
        // Arrange
        let options = write_files(Folder([], []), settings())
        let source = Snapshot([], [lock_row()])
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[],\"blocked_by\":null,\"down\":{\"locked\":true,\"by\":\"migrator\",\"at\":\"2026-01-01T09:00:00Z\",\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a locked database")
      }),
      it("writes who unlocked down, when and why", fn() {
        // Arrange
        let options = write_files(Folder([], []), settings())
        let source = Snapshot([], [unlock_row()])
        // Act
        let finished = observe(["status", "--json"], options, source)
        // Assert
        let assert Finished([document], [], 0) = finished
        document
        |> should
        |> be_equal(
          "{\"migrations\":[],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":\"dara\",\"at\":\"2026-01-02T09:00:00Z\",\"reason\":\"staging copy of production\"}}",
        )
        |> or_fail_with("Expected the JSON of an unlocked database")
      }),
    ]),
  ])
}
