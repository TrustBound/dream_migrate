//// Tests for writing a new migration file.

import dream_migrate/error.{
  BadMigrationName, FileNotWritten, FolderFault, InTransaction,
}
import dream_migrate/internal/migration/create.{create_file}
import dream_migrate/internal/migration/folder.{Migration, read_folder}
import dream_migrate/settings.{folder, settings}
import dream_test/matchers.{
  be_equal, be_error, be_ok, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/empty_build_folder.{empty_build_folder}
import fixtures/plan_inputs.{day_one}
import gleam/option.{Some}
import matchers/extract_cause.{extract_cause}
import matchers/extract_migrations.{extract_migrations}
import matchers/extract_reason.{extract_reason}
import snippets/create_app.{create_index_migration}

pub fn tests() -> TestSuite {
  describe("creating a migration file", [
    group("a new file", [
      it("names the file with its timestamp and its name", fn() {
        // Arrange
        let folder_settings =
          settings() |> folder(empty_build_folder("create_names"))

        // Act
        let path = create_file(folder_settings, "add_thread_index", day_one())

        // Assert
        path
        |> should
        |> be_ok()
        |> be_equal(
          "build/fixtures/create_names/20260101090000-add_thread_index.sql",
        )
        |> or_fail_with("Expected the file to be named with day one")
      }),
      it("writes a file that reads back as a migration", fn() {
        // Arrange
        let folder_settings =
          settings() |> folder(empty_build_folder("create_reads"))
        let _path = create_file(folder_settings, "add_thread_index", day_one())

        // Act
        let read = read_folder(folder_settings)

        // Assert
        read
        |> should
        |> be_ok()
        |> extract_migrations()
        |> be_equal([
          Migration(
            path: "build/fixtures/create_reads/20260101090000-add_thread_index.sql",
            created_at: day_one(),
            name: "add_thread_index",
            name_with_timestamp: "20260101090000-add_thread_index",
            sha256: "178be8553192e2bdaf5c9b113e09d2bf642e8773a78cf44c26c21a9f482f3c00",
            up: "-- Write the SQL that applies the migration here.",
            down: Some("-- Write the SQL that reverts the migration here."),
            transaction: InTransaction,
          ),
        ])
        |> or_fail_with("Expected one migration with both sections")
      }),
      it("names the file with the current time", fn() {
        // Arrange
        let migrations = empty_build_folder("create_now")

        // Act
        let path = create_index_migration(migrations)

        // Assert
        path
        |> should
        |> be_ok()
        |> contain_string("-add_thread_index.sql")
        |> or_fail_with("Expected a file named add_thread_index")
      }),
    ]),
    group("a file that cannot be written", [
      it("refuses a name that is not lowercase letters, digits and _", fn() {
        // Arrange
        let folder_settings =
          settings() |> folder(empty_build_folder("create_bad_name"))

        // Act
        let path = create_file(folder_settings, "Add-Index", day_one())

        // Assert
        path
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(FolderFault(BadMigrationName))
        |> or_fail_with("Expected the name to be refused")
      }),
      it("never overwrites a file", fn() {
        // Arrange
        let folder_settings =
          settings() |> folder(empty_build_folder("create_twice"))
        let _first = create_file(folder_settings, "add_thread_index", day_one())

        // Act
        let path = create_file(folder_settings, "add_thread_index", day_one())

        // Assert
        path
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(FolderFault(FileNotWritten(reason: "eexist")))
        |> or_fail_with("Expected the second file to be refused")
      }),
      it("says why when the folder does not exist", fn() {
        // Arrange
        let folder_settings =
          settings() |> folder("build/fixtures/no_such_folder")

        // Act
        let path = create_file(folder_settings, "add_thread_index", day_one())

        // Assert
        path
        |> should
        |> be_error()
        |> extract_cause()
        |> extract_reason()
        |> be_equal(FolderFault(FileNotWritten(reason: "enoent")))
        |> or_fail_with("Expected the missing folder to be named")
      }),
    ]),
  ])
}
