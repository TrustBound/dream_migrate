//// Tests for the status of the migrations.

import dream_migrate/database.{AppliedMigration, HistoryRow}
import dream_migrate/report
import dream_migrate/settings.{allow_missing_down, folder, settings}
import dream_migrate/status.{
  Applied, Changed, Entry, Failed, Locked, Migration, Missing, NeverLocked,
  Pending, Removed, Repeatable, Status, Unlocked, get_status,
}
import dream_test/matchers.{be_equal, be_error, be_ok, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{read_texts, run_setup_sql}
import fixtures/fake_database.{fake_database}
import fixtures/plan_inputs.{day_one, day_three, day_two, history_row}
import fixtures/status_folders.{
  add_widget_color_folder, applied_add_widget_color, applied_create_widgets,
  both_folder, create_widgets_folder, create_widgets_sha256, empty_folder,
  repeatable_only_folder, widget_kinds_sha256, with_repeatable_folder,
  without_down_folder,
}
import fixtures/test_database.{out_of_range_port_config, with_test_database}
import gleam/option.{None, Some}
import matchers/extract_down_lock.{extract_down_lock}
import matchers/extract_entries.{extract_entries}
import matchers/extract_entry_states.{extract_entry_states}
import matchers/extract_kind_name.{extract_kind_name}
import snippets/migrate_app.{migrate}
import snippets/status_app.{status}

pub fn tests() -> TestSuite {
  describe("the status of the migrations", [
    group("migration files", [
      it("shows an applied migration with when it was applied", fn() {
        // Arrange
        let folder_settings = settings() |> folder(create_widgets_folder)

        // Act
        let found =
          get_status(
            fake_database([applied_create_widgets()], []),
            folder_settings,
          )

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "20260101090000-create_widgets",
            kind: Migration,
            state: Applied,
            applied_at: Some(day_three()),
            can_revert: True,
          ),
        ])
        |> or_fail_with("Expected create_widgets applied on day three")
      }),
      it("shows a pending migration", fn() {
        // Arrange
        let folder_settings = settings() |> folder(create_widgets_folder)

        // Act
        let found = get_status(fake_database([], []), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "20260101090000-create_widgets",
            kind: Migration,
            state: Pending(out_of_order: False),
            applied_at: None,
            can_revert: True,
          ),
        ])
        |> or_fail_with("Expected create_widgets pending")
      }),
      it("marks a pending migration older than the newest applied one", fn() {
        // Arrange
        let folder_settings = settings() |> folder(both_folder)

        // Act
        let found =
          get_status(
            fake_database([applied_add_widget_color()], []),
            folder_settings,
          )

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "20260101090000-create_widgets",
            kind: Migration,
            state: Pending(out_of_order: True),
            applied_at: None,
            can_revert: True,
          ),
          Entry(
            name: "20260102090000-add_widget_color",
            kind: Migration,
            state: Applied,
            applied_at: Some(day_three()),
            can_revert: True,
          ),
        ])
        |> or_fail_with("Expected create_widgets pending out of order")
      }),
      it("shows a changed migration with both hashes in lowercase", fn() {
        // Arrange
        let folder_settings = settings() |> folder(create_widgets_folder)
        let applied = [
          AppliedMigration(
            ..applied_create_widgets(),
            sha256: "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
          ),
        ]

        // Act
        let found = get_status(fake_database(applied, []), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "20260101090000-create_widgets",
            kind: Migration,
            state: Changed(
              applied_sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
              file_sha256: create_widgets_sha256,
            ),
            applied_at: Some(day_three()),
            can_revert: True,
          ),
        ])
        |> or_fail_with("Expected create_widgets changed")
      }),
      it("shows a failed migration, and that it blocks runs", fn() {
        // Arrange
        let folder_settings = settings() |> folder(create_widgets_folder)
        let history = [HistoryRow(..history_row(), outcome: report.Failed)]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> be_equal(Status(
          migrations: [
            Entry(
              name: "20260101090000-create_widgets",
              kind: Migration,
              state: Failed,
              applied_at: None,
              can_revert: True,
            ),
          ],
          blocked_by: Some("20260101090000-create_widgets"),
          down: NeverLocked,
        ))
        |> or_fail_with("Expected create_widgets failed and blocking")
      }),
      it("says a migration with no down section cannot be reverted", fn() {
        // Arrange
        let folder_settings =
          settings() |> folder(without_down_folder) |> allow_missing_down

        // Act
        let found = get_status(fake_database([], []), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "20260101090000-create_widgets",
            kind: Migration,
            state: Pending(out_of_order: False),
            applied_at: None,
            can_revert: False,
          ),
        ])
        |> or_fail_with("Expected create_widgets not revertable")
      }),
      it("shows an applied migration whose file is gone, in its place", fn() {
        // Arrange
        let folder_settings = settings() |> folder(add_widget_color_folder)

        // Act
        let found =
          get_status(
            fake_database([applied_create_widgets()], []),
            folder_settings,
          )

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "20260101090000-create_widgets",
            kind: Migration,
            state: Missing,
            applied_at: Some(day_three()),
            can_revert: False,
          ),
          Entry(
            name: "20260102090000-add_widget_color",
            kind: Migration,
            state: Pending(out_of_order: False),
            applied_at: None,
            can_revert: True,
          ),
        ])
        |> or_fail_with(
          "Expected create_widgets missing, before the pending one",
        )
      }),
    ]),
    group("repeatable files", [
      it("lists repeatable files after the migrations", fn() {
        // Arrange
        let folder_settings = settings() |> folder(with_repeatable_folder)

        // Act
        let found = get_status(fake_database([], []), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "20260101090000-create_widgets",
            kind: Migration,
            state: Pending(out_of_order: False),
            applied_at: None,
            can_revert: True,
          ),
          Entry(
            name: "repeatable/1_widget_kinds",
            kind: Repeatable,
            state: Pending(out_of_order: False),
            applied_at: None,
            can_revert: False,
          ),
        ])
        |> or_fail_with("Expected the migration, then the repeatable file")
      }),
      it("shows an applied repeatable file with its last applied time", fn() {
        // Arrange
        let folder_settings = settings() |> folder(repeatable_only_folder)
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            sha256: Some(widget_kinds_sha256),
            finished_at: Some(day_two()),
          ),
        ]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "repeatable/1_widget_kinds",
            kind: Repeatable,
            state: Applied,
            applied_at: Some(day_two()),
            can_revert: False,
          ),
        ])
        |> or_fail_with("Expected widget_kinds applied on day two")
      }),
      it("shows a changed repeatable file as pending", fn() {
        // Arrange
        let folder_settings = settings() |> folder(repeatable_only_folder)
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            sha256: Some("old"),
            finished_at: Some(day_two()),
          ),
        ]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "repeatable/1_widget_kinds",
            kind: Repeatable,
            state: Pending(out_of_order: False),
            applied_at: Some(day_two()),
            can_revert: False,
          ),
        ])
        |> or_fail_with("Expected widget_kinds pending to run again")
      }),
      it("lists a deleted repeatable file as removed, with when it ran", fn() {
        // Arrange
        let folder_settings = settings() |> folder(empty_folder)
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            sha256: Some(widget_kinds_sha256),
            finished_at: Some(day_one()),
          ),
          HistoryRow(
            ..history_row(),
            id: 2,
            migration: Some("repeatable/1_widget_kinds"),
            sha256: Some("newer"),
            finished_at: Some(day_two()),
          ),
        ]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "repeatable/1_widget_kinds",
            kind: Repeatable,
            state: Removed,
            applied_at: Some(day_two()),
            can_revert: False,
          ),
        ])
        |> or_fail_with("Expected widget_kinds removed, last applied day two")
      }),
      it("lists removed repeatable files after the ones in the folder", fn() {
        // Arrange
        let folder_settings = settings() |> folder(repeatable_only_folder)
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/0_old_settings"),
            sha256: Some("old"),
            finished_at: Some(day_one()),
          ),
        ]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([
          Entry(
            name: "repeatable/1_widget_kinds",
            kind: Repeatable,
            state: Pending(out_of_order: False),
            applied_at: None,
            can_revert: False,
          ),
          Entry(
            name: "repeatable/0_old_settings",
            kind: Repeatable,
            state: Removed,
            applied_at: Some(day_one()),
            can_revert: False,
          ),
        ])
        |> or_fail_with("Expected the removed file after widget_kinds")
      }),
      it("does not list a repeatable file that never applied as removed", fn() {
        // Arrange
        let folder_settings = settings() |> folder(empty_folder)
        let history = [
          HistoryRow(
            ..history_row(),
            migration: Some("repeatable/1_widget_kinds"),
            outcome: report.RolledBack,
          ),
        ]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entries()
        |> be_equal([])
        |> or_fail_with("Expected nothing listed")
      }),
    ]),
    group("the down lock", [
      it("shows down never locked", fn() {
        // Arrange
        let folder_settings = settings() |> folder(empty_folder)

        // Act
        let found =
          get_status(fake_database([], [history_row()]), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_down_lock()
        |> be_equal(NeverLocked)
        |> or_fail_with("Expected down never locked")
      }),
      it("shows who locked down, when and why", fn() {
        // Arrange
        let folder_settings = settings() |> folder(empty_folder)
        let history = [
          HistoryRow(
            ..history_row(),
            action: report.LockDown,
            migration: None,
            started_at: day_one(),
            reason: Some("production"),
          ),
        ]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_down_lock()
        |> be_equal(Locked(
          by: "migrator",
          at: day_one(),
          reason: Some("production"),
        ))
        |> or_fail_with("Expected down locked by migrator on day one")
      }),
      it("shows who unlocked down after a lock", fn() {
        // Arrange
        let folder_settings = settings() |> folder(empty_folder)
        let history = [
          HistoryRow(
            ..history_row(),
            id: 1,
            action: report.LockDown,
            migration: None,
          ),
          HistoryRow(
            ..history_row(),
            id: 2,
            action: report.UnlockDown,
            migration: None,
            done_by: "dara",
            started_at: day_two(),
            reason: Some("staging copy of production"),
          ),
        ]

        // Act
        let found = get_status(fake_database([], history), folder_settings)

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_down_lock()
        |> be_equal(Unlocked(
          by: "dara",
          at: day_two(),
          reason: Some("staging copy of production"),
        ))
        |> or_fail_with("Expected down unlocked on day two")
      }),
    ]),
    group("the status of a database", [
      it("lists every migration of a new database as pending", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let found = status(config, "test/fixtures/runs/order_both")

        // Assert
        found
        |> should
        |> be_ok()
        |> be_equal(Status(
          migrations: [
            Entry(
              name: "20260101090000-create_widgets",
              kind: Migration,
              state: Pending(out_of_order: False),
              applied_at: None,
              can_revert: True,
            ),
            Entry(
              name: "20260102090000-add_widget_colors",
              kind: Migration,
              state: Pending(out_of_order: False),
              applied_at: None,
              can_revert: True,
            ),
          ],
          blocked_by: None,
          down: NeverLocked,
        ))
        |> or_fail_with("Expected both migrations pending")
      }),
      it("shows each applied migration with when it was applied", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(
          config,
          "UPDATE _migrations SET appliedAt = '2026-01-03 09:00:00'",
        )

        // Act
        let found = status(config, "test/fixtures/runs/order_both")

        // Assert
        found
        |> should
        |> be_ok()
        |> be_equal(Status(
          migrations: [
            Entry(
              name: "20260101090000-create_widgets",
              kind: Migration,
              state: Applied,
              applied_at: Some(day_three()),
              can_revert: True,
            ),
            Entry(
              name: "20260102090000-add_widget_colors",
              kind: Migration,
              state: Applied,
              applied_at: Some(day_three()),
              can_revert: True,
            ),
          ],
          blocked_by: None,
          down: NeverLocked,
        ))
        |> or_fail_with("Expected both migrations applied on day three")
      }),
      it("lists a repeatable file that was deleted as removed", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/repeatable_v1")

        // Act
        let found = status(config, "test/fixtures/runs/repeatable_removed")

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entry_states()
        |> be_equal([
          #("20260101090000-create_widget_kinds", Applied),
          #("repeatable/1_widget_kinds", Removed),
        ])
        |> or_fail_with("Expected widget_kinds listed as removed")
      }),
      it("lists a repeatable file that comes back under its own state", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/repeatable_v1")
        let _removed = migrate(config, "test/fixtures/runs/repeatable_removed")

        // Act
        let found = status(config, "test/fixtures/runs/repeatable_v1")

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_entry_states()
        |> be_equal([
          #("20260101090000-create_widget_kinds", Applied),
          #("repeatable/1_widget_kinds", Applied),
        ])
        |> or_fail_with("Expected widget_kinds applied again")
      }),
      it("changes nothing on a new database", fn() {
        use config <- with_test_database()
        // Arrange
        let _found = status(config, "test/fixtures/runs/order_both")

        // Act
        let tables =
          read_texts(
            config,
            "SELECT count(*)::text FROM pg_tables WHERE tablename LIKE '_migration%'",
          )

        // Assert
        tables
        |> should
        |> be_equal(["0"])
        |> or_fail_with("Expected no table of Dream Migrate")
      }),
    ]),
    group("a status that cannot start", [
      it("calls a config that is not valid invalid", fn() {
        // Act
        let found = status(out_of_range_port_config(), create_widgets_folder)

        // Assert
        found
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("invalid")
        |> or_fail_with("Expected an invalid error")
      }),
    ]),
  ])
}
