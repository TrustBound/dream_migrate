//// Tests for how the next run closes a row that a crashed run left
//// running.

import dream_migrate/database.{
  type AppliedMigration, type HistoryRow, HistoryRow,
}
import dream_migrate/error.{NoTransaction}
import dream_migrate/migration.{apply_migrations}
import dream_migrate/report.{
  type Outcome, Applied, Down, Failed, Repair, RolledBack, Running,
}
import dream_migrate/settings.{settings}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/journal.{read_events, record_runs}
import fixtures/plan_inputs.{
  type Folder, Folder, Migration, applied_row, create_widgets, history_row,
}
import fixtures/sql_files.{write_files}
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
          read_settlement(row, folder, [applied_row(create_widgets())])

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
          let outcome = read_settlement(row, folder, [])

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
          // The transaction directive changes the bytes of the SQL file.
          let migration =
            Migration(
              ..create_widgets(),
              transaction: NoTransaction,
              sha256: "2ab6138b305a0f58d2f0fcf2c977f73eb36c3b7a3d253de95fdf38834b952a75",
            )
          let row =
            HistoryRow(
              ..history_row(),
              sha256: Some(migration.sha256),
              outcome: Running,
            )
          let folder = Folder(migrations: [migration], repeatables: [])

          // Act
          let outcome = read_settlement(row, folder, [])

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
        let outcome = read_settlement(row, folder, [])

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
            read_settlement(row, folder, [applied_row(create_widgets())])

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
          // The transaction directive changes the bytes of the SQL file.
          let migration =
            Migration(
              ..create_widgets(),
              transaction: NoTransaction,
              sha256: "2ab6138b305a0f58d2f0fcf2c977f73eb36c3b7a3d253de95fdf38834b952a75",
            )
          let row =
            HistoryRow(
              ..history_row(),
              sha256: Some(migration.sha256),
              action: Down,
              outcome: Running,
            )
          let folder = Folder(migrations: [migration], repeatables: [])

          // Act
          let outcome = read_settlement(row, folder, [applied_row(migration)])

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
        let outcome = read_settlement(row, folder, [])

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
        let outcome = read_settlement(row, folder, [])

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
        let outcome = read_settlement(row, folder, [])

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
        let outcome = read_settlement(row, folder, [])

        // Assert
        outcome
        |> should
        |> be_equal(Failed)
        |> or_fail_with("Expected Failed")
      }),
    ]),
  ])
}

fn read_settlement(
  row: HistoryRow,
  files: Folder,
  applied: List(AppliedMigration),
) -> Outcome {
  let journal = record_runs(applied, [row])
  let assert Ok(_) =
    apply_migrations(journal.database, write_files(files, settings()))
  let assert [first, ..] = read_events(journal.ends)
  let assert True = first.settled_by_next_run
  let assert True = first.id == row.id
  first.outcome
}
