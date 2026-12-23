//// Tests for reading the arguments of the command line.

import dream_migrate/database.{AppliedMigration}
import dream_migrate/settings.{folder, settings}
import dream_test/matchers.{be_equal, contain_string, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/cli_rows.{failed_row, lock_row}
import fixtures/empty_build_folder.{empty_build_folder}
import fixtures/plan_inputs.{
  Folder, add_widget_color, applied_row, create_widgets,
}
import fixtures/sql_files.{write_files}
import fixtures/terminal.{Finished, InvalidPort, Snapshot, observe}

pub fn tests() -> TestSuite {
  describe("the arguments of the command line", [
    group("a command", [
      it("reads migrate", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result = observe(["migrate"], options, Snapshot([], []))
        // Assert
        result
        |> should
        |> be_equal(Finished(
          ["nothing to apply: applied: 0, pending: 0"],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads migrate with --allow-out-of-order", fn() {
        // Arrange
        let options =
          write_files(
            Folder([create_widgets(), add_widget_color()], []),
            settings(),
          )
        // Act
        let result =
          observe(
            ["migrate", "--allow-out-of-order"],
            options,
            Snapshot([applied_row(add_widget_color())], []),
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          ["applied 20260101090000-create_widgets", "applied: 1, pending: 1"],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads status", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result = observe(["status"], options, Snapshot([], []))
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [
            "applied: 0, pending: 0, changed: 0, missing: 0, failed: 0",
            "down: unlocked",
          ],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads status as JSON", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result = observe(["status", "--json"], options, Snapshot([], []))
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [
            "{\"migrations\":[],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
          ],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads validate", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result = observe(["validate"], options, Snapshot([], []))
        // Assert
        result
        |> should
        |> be_equal(Finished(["valid: applied: 0, pending: 0"], [], 0))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads down", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result = observe(["down"], options, Snapshot([], []))
        // Assert
        result
        |> should
        |> be_equal(Finished(["nothing to revert"], [], 0))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads down with its two flags", fn() {
        // Arrange
        let options = write_files(Folder([create_widgets()], []), settings())
        // Act
        let result =
          observe(
            ["down", "--allow-locked-down", "--accept-changed-files"],
            options,
            Snapshot(
              [
                AppliedMigration(
                  ..applied_row(create_widgets()),
                  sha256: "older",
                ),
              ],
              [lock_row()],
            ),
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          ["reverted 20260101090000-create_widgets", "applied: 1, pending: 0"],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads lock-down without a reason", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result = observe(["lock-down"], options, Snapshot([], []))
        // Assert
        result
        |> should
        |> be_equal(Finished(
          ["down: locked (by migrator at 2026-01-01T09:00:00Z)"],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads lock-down with a reason", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result =
          observe(
            ["lock-down", "--reason", "production"],
            options,
            Snapshot([], []),
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [
            "down: locked (by migrator at 2026-01-01T09:00:00Z, reason \"production\")",
          ],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads unlock-down without a reason", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result =
          observe(["unlock-down"], options, Snapshot([], [lock_row()]))
        // Assert
        result
        |> should
        |> be_equal(Finished(
          ["down: unlocked (by dara at 2026-01-02T09:00:00Z)"],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads unlock-down with a reason", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result =
          observe(
            ["unlock-down", "--reason", "staging copy of production"],
            options,
            Snapshot([], [lock_row()]),
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [
            "down: unlocked (by dara at 2026-01-02T09:00:00Z, reason \"staging copy of production\")",
          ],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads repair with the migration and a reason", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result =
          observe(
            [
              "repair",
              "20261201090000-index_chat_messages_thread",
              "--reason",
              "index built by hand",
            ],
            options,
            Snapshot([], [
              failed_row("20261201090000-index_chat_messages_thread"),
            ]),
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [
            "repaired 20261201090000-index_chat_messages_thread (reason: index built by hand)",
            "the next migrate tries it again",
          ],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads repair with the reason before the migration", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result =
          observe(
            [
              "repair",
              "--reason",
              "index built by hand",
              "20261201090000-index_chat_messages_thread",
            ],
            options,
            Snapshot([], [
              failed_row("20261201090000-index_chat_messages_thread"),
            ]),
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [
            "repaired 20261201090000-index_chat_messages_thread (reason: index built by hand)",
            "the next migrate tries it again",
          ],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads repair without a reason", fn() {
        // Arrange
        let options = settings() |> folder("test/fixtures/folders/empty")
        // Act
        let result =
          observe(
            ["repair", "20261201090000-index_chat_messages_thread"],
            options,
            Snapshot([], [
              failed_row("20261201090000-index_chat_messages_thread"),
            ]),
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [
            "repaired 20261201090000-index_chat_messages_thread",
            "the next migrate tries it again",
          ],
          [],
          0,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("reads create with a name", fn() {
        // Arrange
        let options =
          settings() |> folder(empty_build_folder("argument_create"))
        // Act
        let result =
          observe(["create", "add_thread_index"], options, InvalidPort)
        // Assert
        let assert Finished([path], [], 0) = result
        path
        |> should
        |> contain_string("-add_thread_index.sql")
        |> or_fail_with("Expected the requested name")
      }),
    ]),
    group("arguments that are not a command", [
      it("refuses no command", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe([], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: no command given",
            "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a word that is not a command", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["frob"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: frob is not a command",
            "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a flag that the command does not take", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["status", "--lock-down"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: status does not take --lock-down",
            "hint: status takes: --json",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a flag that down does not take", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["down", "--json"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: down does not take --json",
            "hint: down takes: --allow-locked-down, --accept-changed-files",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses the lock-down flag on migrate", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["migrate", "--lock-down"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: migrate does not take --lock-down",
            "hint: migrate takes: --allow-out-of-order",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a flag that lock-down does not take", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["lock-down", "--json"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: lock-down does not take --json",
            "hint: lock-down takes: --reason",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a flag that unlock-down does not take", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["unlock-down", "--json"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: unlock-down does not take --json",
            "hint: unlock-down takes: --reason",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a flag that repair does not take", fn() {
        // Arrange
        let options = settings()
        // Act
        let result =
          observe(
            [
              "repair",
              "20261201090000-index_chat_messages_thread",
              "--lock-down",
            ],
            options,
            InvalidPort,
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: repair does not take --lock-down",
            "hint: repair takes: --reason",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a flag on a command that takes none", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["validate", "--json"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: validate does not take --json",
            "hint: validate takes no flags",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a reason on a command that takes none", fn() {
        // Arrange
        let options = settings()
        // Act
        let result =
          observe(["status", "--reason", "why"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          ["error: status does not take --reason", "hint: status takes: --json"],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a name after a command that takes none", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["migrate", "now"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: migrate does not take now",
            "hint: migrate takes: --allow-out-of-order",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses a second name", fn() {
        // Arrange
        let options = settings()
        // Act
        let result =
          observe(["create", "add_thread_index", "again"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          ["error: create does not take again", "hint: create takes no flags"],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses repair without the migration", fn() {
        // Arrange
        let options = settings()
        // Act
        let result =
          observe(
            ["repair", "--reason", "index built by hand"],
            options,
            InvalidPort,
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: repair needs the name of the failed migration",
            "hint: repair <migration> --reason \"...\"",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses create without a name", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["create"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: create needs a name for the migration",
            "hint: create <name>",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses --reason at the end", fn() {
        // Arrange
        let options = settings()
        // Act
        let result = observe(["unlock-down", "--reason"], options, InvalidPort)
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: --reason needs a text, for example --reason \"staging copy of production\"",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
      it("refuses --reason followed by a flag", fn() {
        // Arrange
        let options = settings()
        // Act
        let result =
          observe(
            [
              "repair",
              "20261201090000-index_chat_messages_thread",
              "--reason",
              "--json",
            ],
            options,
            InvalidPort,
          )
        // Assert
        result
        |> should
        |> be_equal(Finished(
          [],
          [
            "error: --reason needs a text, for example --reason \"staging copy of production\"",
          ],
          1,
        ))
        |> or_fail_with("Expected the full command response")
      }),
    ]),
  ])
}
