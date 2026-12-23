//// Tests for the plan of a run: what it applies and what it refuses.

import dream_migrate/database.{AppliedMigration, HistoryRow}
import dream_migrate/error.{
  AppliedFileMissing, BlockedByFailedRun, ChangedAfterApplied, DownLocked,
  MigrateError, OutOfOrder, PlanFault,
}
import dream_migrate/migration.{run_revert}
import dream_migrate/report.{
  Failed, LockDown, Repair, RolledBack, Running, UnlockDown,
}
import dream_migrate/settings.{set_out_of_order_allowed, settings}
import dream_test/matchers.{
  be_equal, be_error, be_false, be_ok, be_true, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/journal.{record_runs}
import fixtures/plan_inputs.{
  Folder, add_widget_color, applied_row, create_widgets, day_three, history_row,
  widget_kinds,
}
import fixtures/sql_files.{write_files}
import fixtures/started.{Started, is_locked, read_starts}
import gleam/option.{None, Some}
import matchers/extract_cause.{extract_cause}
import matchers/extract_reason.{extract_reason}

pub fn tests() -> TestSuite {
  describe("the plan of a run", [
    group("pending migrations", [
      it("applies every migration to a new database", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = []
        let history = []

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: [
              "20260101090000-create_widgets",
              "20260102090000-add_widget_color",
            ],
            out_of_order: [],
            repeatables: [],
            settled: [],
          ),
        )
        |> or_fail_with("Expected both migrations, in order")
      }),
      it("applies only the migrations that are not applied yet", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [applied_row(create_widgets())]
        let history = [history_row()]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: ["20260102090000-add_widget_color"],
            out_of_order: [],
            repeatables: [],
            settled: [],
          ),
        )
        |> or_fail_with("Expected only add_widget_color")
      }),
      it("applies nothing when every migration is applied", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [
          applied_row(create_widgets()),
          applied_row(add_widget_color()),
        ]
        let history = [history_row()]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(pending: [], out_of_order: [], repeatables: [], settled: []),
        )
        |> or_fail_with("Expected nothing to apply")
      }),
    ]),
    group("migrations out of order", [
      it(
        "refuses a pending migration that is older than the newest applied one",
        fn() {
          // Arrange
          let folder =
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            )
          let applied = [applied_row(add_widget_color())]
          let history = []

          let options = write_files(folder, settings())
          // Act
          let up_plan = read_starts(applied, history, options)

          // Assert
          up_plan
          |> should
          |> be_error()
          |> extract_cause()
          |> be_equal(MigrateError(
            path: Some(options.folder <> "/20260101090000-create_widgets.sql"),
            reason: PlanFault(OutOfOrder(
              newest_applied: "20260102090000-add_widget_color",
            )),
          ))
          |> or_fail_with("Expected create_widgets to be out of order")
        },
      ),
      it(
        "applies an older migration when out of order is allowed, and marks it",
        fn() {
          // Arrange
          let folder =
            Folder(
              migrations: [create_widgets(), add_widget_color()],
              repeatables: [],
            )
          let applied = [applied_row(add_widget_color())]
          let history = []

          let options =
            write_files(folder, settings() |> set_out_of_order_allowed)
          // Act
          let up_plan = read_starts(applied, history, options)

          // Assert
          up_plan
          |> should
          |> be_ok()
          |> be_equal(
            Started(
              pending: ["20260101090000-create_widgets"],
              out_of_order: ["20260101090000-create_widgets"],
              repeatables: [],
              settled: [],
            ),
          )
          |> or_fail_with("Expected create_widgets, marked out of order")
        },
      ),
    ]),
    group("changed files", [
      it("refuses to run when the file of an applied migration changed", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [
          AppliedMigration(
            ..applied_row(create_widgets()),
            sha256: "9999999999999999999999999999999999999999999999999999999999999999",
          ),
        ]
        let history = []

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(options.folder <> "/20260101090000-create_widgets.sql"),
          reason: PlanFault(ChangedAfterApplied(
            applied_sha256: "9999999999999999999999999999999999999999999999999999999999999999",
            file_sha256: "261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35",
          )),
        ))
        |> or_fail_with("Expected the changed file with both hashes")
      }),
    ]),
    group("missing files", [
      it(
        "refuses to run when the file of an applied migration is missing",
        fn() {
          // Arrange
          let folder = Folder(migrations: [add_widget_color()], repeatables: [])
          let applied = [applied_row(create_widgets())]
          let history = [history_row()]

          let options = write_files(folder, settings())
          // Act
          let up_plan = read_starts(applied, history, options)

          // Assert
          up_plan
          |> should
          |> be_error()
          |> extract_cause()
          |> be_equal(MigrateError(
            path: Some(options.folder <> "/20260101090000-create_widgets.sql"),
            reason: PlanFault(AppliedFileMissing(
              migration: "20260101090000-create_widgets",
              folder: options.folder,
            )),
          ))
          |> or_fail_with("Expected the missing create_widgets file")
        },
      ),
    ]),
    group("failed migrations", [
      it("refuses to run while a failed migration is not repaired", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [applied_row(create_widgets())]
        let history = [
          history_row(),
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: None,
          reason: PlanFault(BlockedByFailedRun(
            history_id: 2,
            migration: "20260102090000-add_widget_color",
          )),
        ))
        |> or_fail_with("Expected the run to be blocked by row 2")
      }),
      it("stays blocked when a repair names another row", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [applied_row(create_widgets())]
        let history = [
          history_row(),
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
          HistoryRow(..history_row(), id: 3, action: Repair, repairs: Some(1)),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: None,
          reason: PlanFault(BlockedByFailedRun(
            history_id: 2,
            migration: "20260102090000-add_widget_color",
          )),
        ))
        |> or_fail_with("Expected the run to stay blocked by row 2")
      }),
      it("runs again once the failed migration is repaired", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [applied_row(create_widgets())]
        let history = [
          history_row(),
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: Failed,
          ),
          HistoryRow(..history_row(), id: 3, action: Repair, repairs: Some(2)),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: ["20260102090000-add_widget_color"],
            out_of_order: [],
            repeatables: [],
            settled: [],
          ),
        )
        |> or_fail_with("Expected add_widget_color to be tried again")
      }),
      it("is not blocked by a migration that was rolled back", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [applied_row(create_widgets())]
        let history = [
          history_row(),
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            outcome: RolledBack,
          ),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: ["20260102090000-add_widget_color"],
            out_of_order: [],
            repeatables: [],
            settled: [],
          ),
        )
        |> or_fail_with("Expected add_widget_color to be tried again")
      }),
    ]),
    group("crashed runs", [
      it("settles the history row that a crashed run left running", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [applied_row(create_widgets())]
        let history = [
          history_row(),
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("20260102090000-add_widget_color"),
            finished_at: None,
            outcome: Running,
          ),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: ["20260102090000-add_widget_color"],
            out_of_order: [],
            repeatables: [],
            settled: [2],
          ),
        )
        |> or_fail_with("Expected row 2 to be settled")
      }),
    ]),
    group("repeatable files", [
      it("runs a repeatable file that never ran", fn() {
        // Arrange
        let folder = Folder(migrations: [], repeatables: [widget_kinds()])
        let applied = []
        let history = []

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: [],
            out_of_order: [],
            repeatables: [#("repeatable/1_widget_kinds", widget_kinds().sha256)],
            settled: [],
          ),
        )
        |> or_fail_with("Expected widget_kinds to run")
      }),
      it("runs a repeatable file again when it changed", fn() {
        // Arrange
        let folder =
          Folder(migrations: [], repeatables: [
            widget_kinds(),
          ])
        let applied = []
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            sha256: Some(
              "4444444444444444444444444444444444444444444444444444444444444444",
            ),
          ),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: [],
            out_of_order: [],
            repeatables: [#("repeatable/1_widget_kinds", widget_kinds().sha256)],
            settled: [],
          ),
        )
        |> or_fail_with("Expected the changed widget_kinds to run")
      }),
      it("skips a repeatable file that is unchanged", fn() {
        // Arrange
        let folder = Folder(migrations: [], repeatables: [widget_kinds()])
        let applied = []
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            sha256: Some(widget_kinds().sha256),
          ),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(pending: [], out_of_order: [], repeatables: [], settled: []),
        )
        |> or_fail_with("Expected nothing to run")
      }),
      it("tries a repeatable file again after its last run rolled back", fn() {
        // Arrange
        let folder = Folder(migrations: [], repeatables: [widget_kinds()])
        let applied = []
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            sha256: Some(widget_kinds().sha256),
            outcome: RolledBack,
          ),
        ]

        let options = write_files(folder, settings())
        // Act
        let up_plan = read_starts(applied, history, options)

        // Assert
        up_plan
        |> should
        |> be_ok()
        |> be_equal(
          Started(
            pending: [],
            out_of_order: [],
            repeatables: [#("repeatable/1_widget_kinds", widget_kinds().sha256)],
            settled: [],
          ),
        )
        |> or_fail_with("Expected widget_kinds to run again")
      }),
    ]),
    group("the down lock", [
      it("leaves down unlocked on a new database", fn() {
        // Arrange
        let history = []

        // Act
        let locked = is_locked(history)

        // Assert
        locked
        |> should
        |> be_false()
        |> or_fail_with("Expected down to be unlocked")
      }),
      it("locks down after a lock", fn() {
        // Arrange
        let history = [
          history_row(),
          HistoryRow(..history_row(), id: 2, action: LockDown, migration: None),
        ]

        // Act
        let locked = is_locked(history)

        // Assert
        locked
        |> should
        |> be_true()
        |> or_fail_with("Expected down to be locked")
      }),
      it("unlocks down after an unlock that follows a lock", fn() {
        // Arrange
        let history = [
          HistoryRow(..history_row(), id: 1, action: LockDown, migration: None),
          HistoryRow(
            ..history_row(),
            id: 2,
            action: UnlockDown,
            migration: None,
          ),
        ]

        // Act
        let locked = is_locked(history)

        // Assert
        locked
        |> should
        |> be_false()
        |> or_fail_with("Expected down to be unlocked")
      }),
      it("refuses down while it is locked, with who locked it and when", fn() {
        // Arrange
        let folder = Folder(migrations: [create_widgets()], repeatables: [])
        let applied = [applied_row(create_widgets())]
        let history = [
          history_row(),
          HistoryRow(..history_row(), id: 2, action: LockDown, migration: None),
        ]

        // Act
        let down_plan =
          run_revert(
            record_runs(applied, history).database,
            write_files(folder, settings()),
          )

        // Assert
        down_plan
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(
          PlanFault(DownLocked(
            locked_by: "migrator",
            locked_at: day_three(),
            locked_reason: None,
          )),
        )
        |> or_fail_with("Expected down to be locked by migrator on day three")
      }),
      it("locks down again after a later lock", fn() {
        // Arrange
        let history = [
          HistoryRow(..history_row(), id: 1, action: LockDown, migration: None),
          HistoryRow(
            ..history_row(),
            id: 2,
            action: UnlockDown,
            migration: None,
          ),
          HistoryRow(..history_row(), id: 3, action: LockDown, migration: None),
          history_row(),
        ]

        // Act
        let locked = is_locked(history)

        // Assert
        locked
        |> should
        |> be_true()
        |> or_fail_with("Expected down to be locked")
      }),
    ]),
  ])
}
