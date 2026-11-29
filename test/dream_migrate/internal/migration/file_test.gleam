//// Tests for reading the text of a migration file.

import dream_migrate/error.{
  EmptyDownSection, EmptyUpSection, InTransaction, MarkerOutOfPlace,
  MissingEndMarker, MissingUpMarker, NoTransaction, TextAfterEndMarker,
  UnknownMarker,
}
import dream_migrate/internal/migration/file.{
  MigrationFile, parse_migration_file,
}
import dream_test/matchers.{
  be_equal, be_error, be_ok, have_length, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/sample_migration_files.{
  sample_migration_file, sample_migration_files,
}
import gleam/option.{None, Some}
import matchers/parse_as_migration_files.{parse_as_migration_files}

pub fn tests() -> TestSuite {
  describe("migration files", [
    group("reading a migration file", [
      it("reads the SQL that applies and the SQL that reverts", fn() {
        // Arrange
        let text =
          "--- migration:up\nCREATE TABLE notes (id int);\n--- migration:down\nDROP TABLE notes;\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_ok()
        |> be_equal(MigrationFile(
          up: "CREATE TABLE notes (id int);",
          down: Some("DROP TABLE notes;"),
          transaction: InTransaction,
        ))
        |> or_fail_with("Expected the up and the down SQL, in a transaction")
      }),
      it("runs a file outside a transaction when its up line says so", fn() {
        // Arrange
        let text =
          "--- migration:up:disable_transaction\nCREATE INDEX CONCURRENTLY notes_id ON notes (id);\n--- migration:down\nDROP INDEX notes_id;\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_ok()
        |> be_equal(MigrationFile(
          up: "CREATE INDEX CONCURRENTLY notes_id ON notes (id);",
          down: Some("DROP INDEX notes_id;"),
          transaction: NoTransaction,
        ))
        |> or_fail_with("Expected a file that runs outside a transaction")
      }),
      it("reads a file that has no SQL to revert", fn() {
        // Arrange
        let text =
          "--- migration:up\nINSERT INTO widget_kinds (id) VALUES ('gear');\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_ok()
        |> be_equal(MigrationFile(
          up: "INSERT INTO widget_kinds (id) VALUES ('gear');",
          down: None,
          transaction: InTransaction,
        ))
        |> or_fail_with("Expected a file with no down section")
      }),
      it("keeps comments and blank lines inside the SQL", fn() {
        // Arrange
        let text =
          "--- migration:up\n\n-- The notes of a user.\nCREATE TABLE notes (id int);\n\nCREATE INDEX notes_id ON notes (id);\n\n--- migration:down\nDROP TABLE notes;\n--- migration:end"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_ok()
        |> be_equal(MigrationFile(
          up: "-- The notes of a user.\nCREATE TABLE notes (id int);\n\nCREATE INDEX notes_id ON notes (id);",
          down: Some("DROP TABLE notes;"),
          transaction: InTransaction,
        ))
        |> or_fail_with("Expected the comment and the blank line in the SQL")
      }),
      it("reads a file with Windows line endings", fn() {
        // Arrange
        let text =
          "--- migration:up\r\nCREATE TABLE notes (id int);\r\n--- migration:down\r\nDROP TABLE notes;\r\n--- migration:end\r\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_ok()
        |> be_equal(MigrationFile(
          up: "CREATE TABLE notes (id int);",
          down: Some("DROP TABLE notes;"),
          transaction: InTransaction,
        ))
        |> or_fail_with("Expected the SQL without the line endings")
      }),
      it("allows blank lines before the up line and after the end line", fn() {
        // Arrange
        let text =
          "\n\n--- migration:up\nCREATE TABLE notes (id int);\n--- migration:end\n\n\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_ok()
        |> be_equal(MigrationFile(
          up: "CREATE TABLE notes (id int);",
          down: None,
          transaction: InTransaction,
        ))
        |> or_fail_with("Expected the blank lines to be ignored")
      }),
      it("reads a migration file of an app exactly", fn() {
        // Arrange
        let text = sample_migration_file("20260101090000-create_widgets.sql")

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_ok()
        |> be_equal(MigrationFile(
          up: "-- The widgets of a shop.\nCREATE TABLE widgets (\n  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,\n  name text NOT NULL\n);\n\nCREATE INDEX widgets_name_index ON widgets (name);",
          down: Some("DROP TABLE widgets;"),
          transaction: InTransaction,
        ))
        |> or_fail_with("Expected the sections of the create_widgets migration")
      }),
      it("reads every migration file of an app", fn() {
        // Arrange
        let files = sample_migration_files()

        // Act and Assert
        files
        |> should
        |> parse_as_migration_files()
        |> have_length(6)
        |> or_fail_with("Expected all 6 sample migration files to parse")
      }),
    ]),
    group("refusing a broken migration file", [
      it("refuses an empty file", fn() {
        // Act
        let file = parse_migration_file("")

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MissingUpMarker(line: 1))
        |> or_fail_with("Expected a missing up line at line 1")
      }),
      it("refuses SQL before the up line, and names its line", fn() {
        // Arrange
        let text =
          "\nCREATE TABLE notes (id int);\n--- migration:up\nSELECT 1;\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MissingUpMarker(line: 2))
        |> or_fail_with("Expected a missing up line at line 2")
      }),
      it("refuses a file that starts with its end line", fn() {
        // Arrange
        let text = "--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MissingUpMarker(line: 1))
        |> or_fail_with("Expected a missing up line at line 1")
      }),
      it("refuses a marker that it does not know, and names it", fn() {
        // Arrange
        let text =
          "--- migration:up:no_transaction\nCREATE INDEX CONCURRENTLY notes_id ON notes (id);\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(UnknownMarker(
          line: 1,
          marker: "--- migration:up:no_transaction",
        ))
        |> or_fail_with("Expected an unknown marker at line 1")
      }),
      it("refuses an unknown marker inside the SQL that applies", fn() {
        // Arrange
        let text =
          "--- migration:up\nSELECT 1;\n--- migration:dwon\nSELECT 2;\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(UnknownMarker(line: 3, marker: "--- migration:dwon"))
        |> or_fail_with("Expected an unknown marker at line 3")
      }),
      it("refuses an unknown marker inside the SQL that reverts", fn() {
        // Arrange
        let text =
          "--- migration:up\nSELECT 1;\n--- migration:down\nSELECT 2;\n--- migration:ned\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(UnknownMarker(line: 5, marker: "--- migration:ned"))
        |> or_fail_with("Expected an unknown marker at line 5")
      }),
      it("refuses a second up line", fn() {
        // Arrange
        let text =
          "--- migration:up\nSELECT 1;\n--- migration:up\nSELECT 2;\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MarkerOutOfPlace(line: 3, marker: "--- migration:up"))
        |> or_fail_with("Expected an up line out of place at line 3")
      }),
      it("refuses an up line inside the SQL that reverts", fn() {
        // Arrange
        let text =
          "--- migration:up\nSELECT 1;\n--- migration:down\nSELECT 2;\n--- migration:up\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MarkerOutOfPlace(line: 5, marker: "--- migration:up"))
        |> or_fail_with("Expected an up line out of place at line 5")
      }),
      it("refuses a second down line", fn() {
        // Arrange
        let text =
          "--- migration:up\nSELECT 1;\n--- migration:down\nSELECT 2;\n--- migration:down\nSELECT 3;\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MarkerOutOfPlace(line: 5, marker: "--- migration:down"))
        |> or_fail_with("Expected a down line out of place at line 5")
      }),
      it("refuses a file with no SQL to apply", fn() {
        // Arrange
        let text =
          "--- migration:up\n\n--- migration:down\nDROP TABLE notes;\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(EmptyUpSection(line: 1))
        |> or_fail_with("Expected an empty up section at line 1")
      }),
      it("refuses a file with no SQL to apply and no down line", fn() {
        // Arrange
        let text = "--- migration:up\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(EmptyUpSection(line: 1))
        |> or_fail_with("Expected an empty up section at line 1")
      }),
      it("refuses a down line with no SQL after it", fn() {
        // Arrange
        let text =
          "--- migration:up\nCREATE TABLE notes (id int);\n--- migration:down\n\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(EmptyDownSection(line: 3))
        |> or_fail_with("Expected an empty down section at line 3")
      }),
      it("refuses a file that ends before its end line", fn() {
        // Arrange
        let text =
          "--- migration:up\nCREATE TABLE notes (id int);\n--- migration:down\nDROP TABLE notes;\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MissingEndMarker(line: 4))
        |> or_fail_with("Expected a missing end line after line 4")
      }),
      it("refuses a file that ends inside the SQL that applies", fn() {
        // Arrange
        let text = "--- migration:up\nCREATE TABLE notes (id int);"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(MissingEndMarker(line: 2))
        |> or_fail_with("Expected a missing end line after line 2")
      }),
      it("refuses SQL after the end line", fn() {
        // Arrange
        let text =
          "--- migration:up\nSELECT 1;\n--- migration:end\n\nDROP TABLE notes;\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(TextAfterEndMarker(line: 5))
        |> or_fail_with("Expected text after the end line at line 5")
      }),
      it("refuses a second end line", fn() {
        // Arrange
        let text =
          "--- migration:up\nSELECT 1;\n--- migration:end\n--- migration:end\n"

        // Act
        let file = parse_migration_file(text)

        // Assert
        file
        |> should
        |> be_error()
        |> be_equal(TextAfterEndMarker(line: 4))
        |> or_fail_with("Expected text after the end line at line 4")
      }),
    ]),
  ])
}
