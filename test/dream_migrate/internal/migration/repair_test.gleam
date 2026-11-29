//// Tests for which failed run a repair points at.

import dream_migrate/database.{HistoryRow}
import dream_migrate/error.{AlreadyRepaired, MigrateError, NotFailed, PlanFault}
import dream_migrate/internal/migration/repair.{repair_target}
import dream_migrate/report.{Down, Failed, Repair}
import dream_test/matchers.{be_equal, be_error, be_ok, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/plan_inputs.{day_three, history_row}
import gleam/option.{None, Some}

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
        let target = repair_target(history, "20260102090000-add_widget_color")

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
        let target = repair_target(history, "20260101090000-create_widgets")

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
        let target = repair_target(history, "20260101090000-create_widgets")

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
        let target = repair_target(history, "20260102090000-add_widget_color")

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
          let target = repair_target(history, "20260102090000-add_widget_color")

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
