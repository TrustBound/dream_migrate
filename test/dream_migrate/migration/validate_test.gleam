//// Tests for checking a migration folder against the applied
//// migrations.

import dream_migrate/database.{AppliedMigration}
import dream_migrate/migration.{validate_migrations}
import dream_migrate/report.{ChangedFile, SharedTimestamp, Validation}
import dream_migrate/settings.{settings}
import dream_test/matchers.{be_equal, be_ok, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/fake_database.{fake_database}
import fixtures/plan_inputs.{
  Folder, add_widget_color, applied_row, create_widgets, day_one,
}
import fixtures/sql_files.{write_files}

pub fn tests() -> TestSuite {
  describe("checking the migrations", [
    group("what the check finds", [
      it("nothing wrong on a database with no applied migration", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = []

        // Act
        let validation =
          validate_migrations(
            fake_database(applied, []),
            write_files(folder, settings()),
          )

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [],
            missing: [],
            out_of_order: [],
            shared_timestamps: [],
          ),
        )
        |> or_fail_with("Expected nothing wrong")
      }),
      it("nothing wrong when the folder matches the applied migrations", fn() {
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

        // Act
        let validation =
          validate_migrations(
            fake_database(applied, []),
            write_files(folder, settings()),
          )

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [],
            missing: [],
            out_of_order: [],
            shared_timestamps: [],
          ),
        )
        |> or_fail_with(
          "Expected nothing wrong when the folder matches the applied migrations",
        )
      }),
      it("a file that changed after it was applied", fn() {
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

        // Act
        let validation =
          validate_migrations(
            fake_database(applied, []),
            write_files(folder, settings()),
          )

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [
              ChangedFile(
                migration: "20260101090000-create_widgets",
                applied_sha256: "9999999999999999999999999999999999999999999999999999999999999999",
                file_sha256: create_widgets().sha256,
              ),
            ],
            missing: [],
            out_of_order: [],
            shared_timestamps: [],
          ),
        )
        |> or_fail_with("Expected a file that changed after it was applied")
      }),
      it("no change for a hash that cigogne stored in capitals", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [
          AppliedMigration(
            ..applied_row(create_widgets()),
            sha256: "261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35",
          ),
          AppliedMigration(
            ..applied_row(add_widget_color()),
            sha256: "c3ffe34260e03fe770872d9a6588da08bb8ef9dec7377b32e9460e8d26dc3743",
          ),
        ]

        // Act
        let validation =
          validate_migrations(
            fake_database(applied, []),
            write_files(folder, settings()),
          )

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [],
            missing: [],
            out_of_order: [],
            shared_timestamps: [],
          ),
        )
        |> or_fail_with(
          "Expected no change for a hash that cigogne stored in capitals",
        )
      }),
      it("an applied migration whose file is missing", fn() {
        // Arrange
        let folder = Folder(migrations: [create_widgets()], repeatables: [])
        let applied = [
          applied_row(create_widgets()),
          applied_row(add_widget_color()),
        ]

        // Act
        let validation =
          validate_migrations(
            fake_database(applied, []),
            write_files(folder, settings()),
          )

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [],
            missing: ["20260102090000-add_widget_color"],
            out_of_order: [],
            shared_timestamps: [],
          ),
        )
        |> or_fail_with("Expected an applied migration whose file is missing")
      }),
      it("a pending migration older than the newest applied one", fn() {
        // Arrange
        let folder =
          Folder(
            migrations: [create_widgets(), add_widget_color()],
            repeatables: [],
          )
        let applied = [applied_row(add_widget_color())]

        // Act
        let validation =
          validate_migrations(
            fake_database(applied, []),
            write_files(folder, settings()),
          )

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [],
            missing: [],
            out_of_order: ["20260101090000-create_widgets"],
            shared_timestamps: [],
          ),
        )
        |> or_fail_with(
          "Expected a pending migration older than the newest applied one",
        )
      }),
      it("applied migrations that share a timestamp", fn() {
        // Arrange
        let folder = Folder(migrations: [create_widgets()], repeatables: [])
        let applied = [
          applied_row(create_widgets()),
          AppliedMigration(
            ..applied_row(create_widgets()),
            name: "create_gadgets",
          ),
        ]

        // Act
        let validation =
          validate_migrations(
            fake_database(applied, []),
            write_files(folder, settings()),
          )

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [],
            missing: [],
            out_of_order: [],
            shared_timestamps: [
              SharedTimestamp(created_at: day_one(), names: [
                "create_widgets",
                "create_gadgets",
              ]),
            ],
          ),
        )
        |> or_fail_with("Expected applied migrations that share a timestamp")
      }),
    ]),
  ])
}
