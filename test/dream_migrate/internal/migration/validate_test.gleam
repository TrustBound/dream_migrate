//// Tests for checking a migration folder against the applied
//// migrations.

import dream_migrate/database.{AppliedMigration}
import dream_migrate/internal/migration/folder.{Folder}
import dream_migrate/internal/migration/validate.{validate}
import dream_migrate/report.{ChangedFile, SharedTimestamp, Validation}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/plan_inputs.{
  add_widget_color, applied_row, create_widgets, day_one,
}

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
        let validation = validate(folder, applied)

        // Assert
        validation
        |> should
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
        let validation = validate(folder, applied)

        // Assert
        validation
        |> should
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
        let validation = validate(folder, applied)

        // Assert
        validation
        |> should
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
            sha256: "1111111111111111111111111111111111111111111111111111111111111111",
          ),
          AppliedMigration(
            ..applied_row(add_widget_color()),
            sha256: "2222222222222222222222222222222222222222222222222222222222222222",
          ),
        ]

        // Act
        let validation = validate(folder, applied)

        // Assert
        validation
        |> should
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
        let validation = validate(folder, applied)

        // Assert
        validation
        |> should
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
        let validation = validate(folder, applied)

        // Assert
        validation
        |> should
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
        let validation = validate(folder, applied)

        // Assert
        validation
        |> should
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
