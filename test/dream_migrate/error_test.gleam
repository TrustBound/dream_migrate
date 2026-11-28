//// Tests for what an error of Dream Migrate tells: its kind, its message,
//// its file and its line.

import dream_migrate/error.{DatabaseFailure, InTransaction, NoTransaction}
import dream_migrate/error/messages.{migrate_error_to_error}
import dream_migrate/folder.{read_folder}
import dream_test/matchers.{
  be_equal, be_error, be_none, be_some, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/failed_migration.{
  failed_migration, failed_migration_without_sql_state,
}
import fixtures/unreadable_folder.{unreadable_folder}
import gleam/option.{None, Some}
import matchers/extract_database_failure.{extract_database_failure}
import matchers/extract_kind_name.{extract_kind_name}
import matchers/extract_line_number.{extract_line_number}
import matchers/extract_message.{extract_message}
import matchers/extract_migration_path.{extract_migration_path}
import matchers/extract_split_hint.{extract_split_hint}

pub fn tests() -> TestSuite {
  describe("errors", [
    group("where the fault is", [
      it("names the line of a broken migration file", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_line_number()
        |> be_some()
        |> be_equal(3)
        |> or_fail_with("Expected line 3")
      }),
      it("names the file of a broken migration", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_migration_path()
        |> be_some()
        |> be_equal(
          "test/fixtures/folders/broken_file/20260101000000-create_notes.sql",
        )
        |> or_fail_with("Expected the path of the broken file")
      }),
      it("names no line for a fault that is not inside a file", fn() {
        // Arrange
        let path = "test/fixtures/folders/same_timestamp"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_line_number()
        |> be_none()
        |> or_fail_with("Expected no line")
      }),
    ]),
    group("the kind of a fault", [
      it("calls a migration file that breaks a rule invalid", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("invalid")
        |> or_fail_with("Expected an invalid error")
      }),
      it("calls a folder that cannot be read a failure", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
      it("calls a file that cannot be read a failure", fn() {
        // Arrange
        let path = unreadable_folder()

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
    ]),
    group("a migration that the database refused", [
      it("calls a migration that the database refused a failure", fn() {
        // Arrange
        let error = failed_migration(InTransaction, "23505")

        // Act
        let dream_error = migrate_error_to_error(error)

        // Assert
        dream_error
        |> should
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
      it("gives what the database said", fn() {
        // Arrange
        let error =
          migrate_error_to_error(failed_migration(InTransaction, "23505"))

        // Act and Assert
        error
        |> should
        |> extract_database_failure()
        |> be_some()
        |> be_equal(DatabaseFailure(
          sql_state: Some("23505"),
          message: "CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
          detail: None,
          hint: None,
          position: None,
          described: "ERROR 23505: CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
        ))
        |> or_fail_with("Expected the database failure")
      }),
      it("gives no database failure for a broken file", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_database_failure()
        |> be_none()
        |> or_fail_with("Expected no database failure")
      }),
      it(
        "tells to split a file outside a transaction that holds more than one statement",
        fn() {
          // Arrange
          let error =
            migrate_error_to_error(failed_migration(NoTransaction, "25001"))

          // Act and Assert
          error
          |> should
          |> extract_split_hint()
          |> be_some()
          |> be_equal(
            "This file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
          )
          |> or_fail_with("Expected the split hint")
        },
      ),
      it(
        "gives no split hint when the same failure happens inside a transaction",
        fn() {
          // Arrange
          let error =
            migrate_error_to_error(failed_migration(InTransaction, "25001"))

          // Act and Assert
          error
          |> should
          |> extract_split_hint()
          |> be_none()
          |> or_fail_with("Expected no split hint")
        },
      ),
      it(
        "gives no split hint for another failure of a file outside a transaction",
        fn() {
          // Arrange
          let error =
            migrate_error_to_error(failed_migration(NoTransaction, "23505"))

          // Act and Assert
          error
          |> should
          |> extract_split_hint()
          |> be_none()
          |> or_fail_with("Expected no split hint")
        },
      ),
      it("gives no split hint when the database sent no SQLSTATE", fn() {
        // Arrange
        let error = migrate_error_to_error(failed_migration_without_sql_state())

        // Act and Assert
        error
        |> should
        |> extract_split_hint()
        |> be_none()
        |> or_fail_with("Expected no split hint")
      }),
      it("gives no split hint for a broken file", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_split_hint()
        |> be_none()
        |> or_fail_with("Expected no split hint")
      }),
      it("names no line for a migration that the database refused", fn() {
        // Arrange
        let error =
          migrate_error_to_error(failed_migration(NoTransaction, "25001"))

        // Act and Assert
        error
        |> should
        |> extract_line_number()
        |> be_none()
        |> or_fail_with("Expected no line")
      }),
    ]),
    group("what the message says", [
      it("says that SQL comes before the up line", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_without_up_marker"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_without_up_marker/20260101000000-create_notes.sql:1: the file needs the line --- migration:up before its SQL",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_without_up_marker/20260101000000-create_notes.sql:1: the file needs the line --- migration:up before its SQL",
        )
      }),
      it("names a marker that it does not know", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_unknown_marker"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_unknown_marker/20260101000000-create_notes.sql:3: --- migration:dwon is not a marker that Dream Migrate knows",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_unknown_marker/20260101000000-create_notes.sql:3: --- migration:dwon is not a marker that Dream Migrate knows",
        )
      }),
      it("names a marker that is out of place", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/broken_file/20260101000000-create_notes.sql:3: --- migration:up is out of place",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/broken_file/20260101000000-create_notes.sql:3: --- migration:up is out of place",
        )
      }),
      it("says that the up section has no SQL", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_empty_up"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_empty_up/20260101000000-create_notes.sql:1: the up section has no SQL",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_empty_up/20260101000000-create_notes.sql:1: the up section has no SQL",
        )
      }),
      it("says that the down section has no SQL", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_empty_down"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_empty_down/20260101000000-create_notes.sql:3: the down section has no SQL",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_empty_down/20260101000000-create_notes.sql:3: the down section has no SQL",
        )
      }),
      it("says that the file ends before its end line", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_without_end_marker"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_without_end_marker/20260101000000-create_notes.sql:4: the file ends before its --- migration:end line",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_without_end_marker/20260101000000-create_notes.sql:4: the file ends before its --- migration:end line",
        )
      }),
      it("says that only blank lines may follow the end line", fn() {
        // Arrange
        let path = "test/fixtures/folders/file_with_text_after_end"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/file_with_text_after_end/20260101000000-create_notes.sql:6: only blank lines may follow --- migration:end",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/file_with_text_after_end/20260101000000-create_notes.sql:6: only blank lines may follow --- migration:end",
        )
      }),
      it("says why a folder cannot be read", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/missing: the folder cannot be read (enoent)",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/missing: the folder cannot be read (enoent)",
        )
      }),
      it("says why a file cannot be read", fn() {
        // Arrange
        let path = unreadable_folder()

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "build/fixtures/unreadable/20260101000000-create_notes.sql: the file cannot be read (eacces)",
        )
        |> or_fail_with(
          "Expected the message: build/fixtures/unreadable/20260101000000-create_notes.sql: the file cannot be read (eacces)",
        )
      }),
      it("says that a file is not text", fn() {
        // Arrange
        let path = "test/fixtures/folders/not_text"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/not_text/20260101000000-create_notes.sql: the file is not UTF-8 text",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/not_text/20260101000000-create_notes.sql: the file is not UTF-8 text",
        )
      }),
      it("shows how a migration file is named", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_with_capitals"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/name_with_capitals/20260101000000-Create_Notes.sql: a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/name_with_capitals/20260101000000-Create_Notes.sql: a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql",
        )
      }),
      it("shows how a repeatable file is named", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_bad_name"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_with_bad_name/repeatable/widget_kinds.sql: a repeatable file is named {number}_{name}.sql, for example 1_widget_kinds.sql",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/repeatable_with_bad_name/repeatable/widget_kinds.sql: a repeatable file is named {number}_{name}.sql, for example 1_widget_kinds.sql",
        )
      }),
      it("says what a migration folder may hold", fn() {
        // Arrange
        let path = "test/fixtures/folders/unexpected_folder"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/unexpected_folder/archive: a migration folder holds only migration files and the folder repeatable, which holds only files",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/unexpected_folder/archive: a migration folder holds only migration files and the folder repeatable, which holds only files",
        )
      }),
      it("names both files with one timestamp", fn() {
        // Arrange
        let path = "test/fixtures/folders/same_timestamp"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/same_timestamp/20260101000000-create_users.sql: has the same timestamp as test/fixtures/folders/same_timestamp/20260101000000-create_notes.sql, so give one of them a new timestamp",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/same_timestamp/20260101000000-create_users.sql: has the same timestamp as test/fixtures/folders/same_timestamp/20260101000000-create_notes.sql, so give one of them a new timestamp",
        )
      }),
      it("names both repeatable files with one number", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_same_number"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_with_same_number/repeatable/1_widget_sizes.sql: has the same number as test/fixtures/folders/repeatable_with_same_number/repeatable/1_widget_kinds.sql, so give one of them a new number",
        )
        |> or_fail_with("Expected both files with the number 1")
      }),
      it("says what the database said about a failed migration", fn() {
        // Arrange
        let error = failed_migration(NoTransaction, "25001")

        // Act
        let dream_error = migrate_error_to_error(error)

        // Assert
        dream_error
        |> should
        |> extract_message()
        |> be_equal(
          "priv/migrations/20260103090000-index_widget_color.sql: the database refused the migration: ERROR 25001: CREATE INDEX CONCURRENTLY cannot run inside a transaction block",
        )
        |> or_fail_with("Expected the database's own description")
      }),
      it("says that a migration has no down section", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing_down"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/missing_down/20260101000000-create_notes.sql: the file has no --- migration:down section",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/missing_down/20260101000000-create_notes.sql: the file has no --- migration:down section",
        )
      }),
      it("says that a repeatable file is never reverted", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_down"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_with_down/repeatable/1_widget_kinds.sql: a repeatable file has no --- migration:down section, because it is never reverted",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/repeatable_with_down/repeatable/1_widget_kinds.sql: a repeatable file has no --- migration:down section, because it is never reverted",
        )
      }),
      it("says that a repeatable file runs in a transaction", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_without_transaction"

        // Act
        let folder = read_folder(path, allow_missing_down: False)

        // Assert
        folder
        |> should
        |> be_error()
        |> extract_message()
        |> be_equal(
          "test/fixtures/folders/repeatable_without_transaction/repeatable/1_widget_kinds.sql: a repeatable file always runs in a transaction, so its up line is --- migration:up",
        )
        |> or_fail_with(
          "Expected the message: test/fixtures/folders/repeatable_without_transaction/repeatable/1_widget_kinds.sql: a repeatable file always runs in a transaction, so its up line is --- migration:up",
        )
      }),
    ]),
  ])
}
