//// Tests for how the next run closes a row that a crashed run left
//// running.

import dream_migrate/database.{HistoryRow}
import dream_migrate/error.{NoTransaction}
import dream_migrate/internal/migration/folder.{Folder, Migration}
import dream_migrate/internal/migration/settle.{settled_outcome}
import dream_migrate/report.{Applied, Down, Failed, Repair, RolledBack, Running}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/plan_inputs.{applied_row, create_widgets, history_row}
import gleam/option.{None, Some}

pub fn tests() -> TestSuite {
  describe("closing a row that a crashed run left running", [
    group("an up", [
      it("closes it as applied when its migration is recorded", fn() {
        // Arrange
        let row = HistoryRow(..history_row(), outcome: Running)
        let folder = Folder(migrations: [create_widgets()], repeatables: [])

        // Act
        let outcome =
          settled_outcome(row, folder, [applied_row(create_widgets())])

        // Assert
        outcome
        |> should
        |> be_equal(Applied)
        |> or_fail_with("Expected Applied")
      }),
      it(
        "closes it as rolled back inside a transaction when it is not recorded",
        fn() {
          // Arrange
          let row = HistoryRow(..history_row(), outcome: Running)
          let folder = Folder(migrations: [create_widgets()], repeatables: [])

          // Act
          let outcome = settled_outcome(row, folder, [])

          // Assert
          outcome
          |> should
          |> be_equal(RolledBack)
          |> or_fail_with("Expected RolledBack")
        },
      ),
      it(
        "closes it as failed outside a transaction when it is not recorded",
        fn() {
          // Arrange
          let row = HistoryRow(..history_row(), outcome: Running)
          let folder =
            Folder(
              migrations: [
                Migration(..create_widgets(), transaction: NoTransaction),
              ],
              repeatables: [],
            )

          // Act
          let outcome = settled_outcome(row, folder, [])

          // Assert
          outcome
          |> should
          |> be_equal(Failed)
          |> or_fail_with("Expected Failed")
        },
      ),
    ]),
    group("a down", [
      it("closes it as applied when its record is gone", fn() {
        // Arrange
        let row = HistoryRow(..history_row(), action: Down, outcome: Running)
        let folder = Folder(migrations: [create_widgets()], repeatables: [])

        // Act
        let outcome = settled_outcome(row, folder, [])

        // Assert
        outcome
        |> should
        |> be_equal(Applied)
        |> or_fail_with("Expected Applied")
      }),
      it(
        "closes it as rolled back inside a transaction when its record stays",
        fn() {
          // Arrange
          let row = HistoryRow(..history_row(), action: Down, outcome: Running)
          let folder = Folder(migrations: [create_widgets()], repeatables: [])

          // Act
          let outcome =
            settled_outcome(row, folder, [applied_row(create_widgets())])

          // Assert
          outcome
          |> should
          |> be_equal(RolledBack)
          |> or_fail_with("Expected RolledBack")
        },
      ),
      it(
        "closes it as failed outside a transaction when its record stays",
        fn() {
          // Arrange
          let row = HistoryRow(..history_row(), action: Down, outcome: Running)
          let folder =
            Folder(
              migrations: [
                Migration(..create_widgets(), transaction: NoTransaction),
              ],
              repeatables: [],
            )

          // Act
          let outcome =
            settled_outcome(row, folder, [applied_row(create_widgets())])

          // Assert
          outcome
          |> should
          |> be_equal(Failed)
          |> or_fail_with("Expected Failed")
        },
      ),
    ]),
    group("other rows", [
      it("closes a repeatable file as rolled back, to run it again", fn() {
        // Arrange
        let row =
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            outcome: Running,
          )
        let folder = Folder(migrations: [create_widgets()], repeatables: [])

        // Act
        let outcome = settled_outcome(row, folder, [])

        // Assert
        outcome
        |> should
        |> be_equal(RolledBack)
        |> or_fail_with("Expected RolledBack")
      }),
      it("closes a row whose file is gone as failed", fn() {
        // Arrange
        let row =
          HistoryRow(
            ..history_row(),
            migration: Some("20260109090000-drop_widgets"),
            outcome: Running,
          )
        let folder = Folder(migrations: [create_widgets()], repeatables: [])

        // Act
        let outcome = settled_outcome(row, folder, [])

        // Assert
        outcome
        |> should
        |> be_equal(Failed)
        |> or_fail_with("Expected Failed")
      }),
      it("closes a row with no migration as failed", fn() {
        // Arrange
        let row = HistoryRow(..history_row(), migration: None, outcome: Running)
        let folder = Folder(migrations: [create_widgets()], repeatables: [])

        // Act
        let outcome = settled_outcome(row, folder, [])

        // Assert
        outcome
        |> should
        |> be_equal(Failed)
        |> or_fail_with("Expected Failed")
      }),
      it("closes any other running row as failed", fn() {
        // Arrange
        let row = HistoryRow(..history_row(), action: Repair, outcome: Running)
        let folder = Folder(migrations: [create_widgets()], repeatables: [])

        // Act
        let outcome = settled_outcome(row, folder, [])

        // Assert
        outcome
        |> should
        |> be_equal(Failed)
        |> or_fail_with("Expected Failed")
      }),
    ]),
  ])
}
