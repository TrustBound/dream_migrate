//// Tests for which failed run a repair points at.

import dream_errors.{get_cause}
import dream_migrate/database.{type HistoryRow, HistoryRow}
import dream_migrate/error.{
  type MigrateError, AlreadyRepaired, MigrateError, NotFailed, PlanFault,
}
import dream_migrate/migration.{run_repair}
import dream_migrate/report.{Down, Failed, Repair}
import dream_migrate/settings.{settings}
import dream_test/matchers.{be_equal, be_error, be_ok, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/journal.{read_events, record_runs}
import fixtures/plan_inputs.{day_three, history_row}
import gleam/list.{find}
import gleam/option.{None, Some}
import gleam/result.{map_error, try}

pub fn tests() -> TestSuite {
  describe("the failed run that a repair points at", [
    group("a failed run", [
      it("points at the newest failed run of the migration", fn() {
        // Arrange
        let history = [
          history_row(),
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
        ]

        // Act
        let target =
          get_repaired_row(history, "20260102090000-add_widget_color")

        // Assert
        target
        |> should
        |> be_ok()
        |> be_equal(
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
        )
        |> or_fail_with("Expected row 2")
      }),
      it("points at a failed down run", fn() {
        // Arrange
        let history = [
          history_row(),
          HistoryRow(..history_row(), id: 2, action: Down, outcome: Failed),
        ]

        // Act
        let target = get_repaired_row(history, "20260101090000-create_widgets")

        // Assert
        target
        |> should
        |> be_ok()
        |> be_equal(
          HistoryRow(..history_row(), id: 2, action: Down, outcome: Failed),
        )
        |> or_fail_with("Expected the failed down row")
      }),
    ]),
    group("refusing a repair", [
      it("refuses a migration whose newest run did not fail", fn() {
        // Arrange
        let history = [
          HistoryRow(..history_row(), outcome: Failed),
          HistoryRow(..history_row(), id: 2),
        ]

        // Act
        let target = get_repaired_row(history, "20260101090000-create_widgets")

        // Assert
        target
        |> should
        |> be_error()
        |> be_equal(MigrateError(
          path: None,
          reason: PlanFault(NotFailed(
            migration: "20260101090000-create_widgets",
          )),
        ))
        |> or_fail_with("Expected NotFailed")
      }),
      it("refuses a migration that never ran", fn() {
        // Arrange
        let history = [history_row()]

        // Act
        let target =
          get_repaired_row(history, "20260102090000-add_widget_color")

        // Assert
        target
        |> should
        |> be_error()
        |> be_equal(MigrateError(
          path: None,
          reason: PlanFault(NotFailed(
            migration: "20260102090000-add_widget_color",
          )),
        ))
        |> or_fail_with("Expected NotFailed")
      }),
      it(
        "refuses a failed run that is repaired already, and names who repaired it and when",
        fn() {
          // Arrange
          let history = [
            history_row(),
            HistoryRow(
              ..history_row(),
              id: 2,
              migration: Some("20260102090000-add_widget_color"),
              outcome: Failed,
            ),
            HistoryRow(
              ..history_row(),
              id: 3,
              action: Repair,
              migration: Some("20260102090000-add_widget_color"),
              repairs: Some(2),
            ),
          ]

          // Act
          let target =
            get_repaired_row(history, "20260102090000-add_widget_color")

          // Assert
          target
          |> should
          |> be_error()
          |> be_equal(MigrateError(
            path: None,
            reason: PlanFault(AlreadyRepaired(
              migration: "20260102090000-add_widget_color",
              repaired_by: "migrator",
              repaired_at: day_three(),
            )),
          ))
          |> or_fail_with("Expected AlreadyRepaired by migrator")
        },
      ),
    ]),
  ])
}

fn get_repaired_row(
  history: List(HistoryRow),
  name: String,
) -> Result(HistoryRow, MigrateError) {
  let journal = record_runs([], history)
  use Nil <- try(
    run_repair(journal.database, settings(), name, None) |> map_error(get_cause),
  )
  let assert [row] = read_events(journal.starts)
  let assert Repair = row.action
  let assert Ok(repaired) =
    find(history, fn(item) { Some(item.id) == row.repairs })
  Ok(repaired)
}
