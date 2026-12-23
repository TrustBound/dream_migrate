//// Tests for writing a new migration file.

import dream_migrate/error.{
  BadMigrationName, FileNotWritten, FolderFault, InTransaction,
}
import dream_migrate/migration.{create_migration}
import dream_migrate/settings.{folder, settings}
import dream_test/matchers.{
  be_equal, be_error, be_ok, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/empty_build_folder.{empty_build_folder}
import fixtures/observed_sql.{read_folder_runs}
import fixtures/plan_inputs.{Migration}
import fixtures/sql_files.{write_sql_file}
import gleam/int.{range}
import gleam/list.{contains}
import gleam/option.{Some}
import gleam/string.{length, replace, slice}
import gleam/time/duration.{seconds}
import gleam/time/timestamp.{
  from_unix_seconds, system_time, to_rfc3339, to_unix_seconds_and_nanoseconds,
}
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

        let #(before, _) = to_unix_seconds_and_nanoseconds(system_time())

        // Act
        let created = create_migration(folder_settings, "add_thread_index")

        // Assert
        let assert Ok(path) = created
        let #(after, _) = to_unix_seconds_and_nanoseconds(system_time())
        let possible =
          range(before, after + 1, [], fn(paths, instant) {
            [format_path(folder_settings.folder, instant), ..paths]
          })
        contains(possible, path)
        |> should
        |> be_equal(True)
        |> or_fail_with("Expected the creation time in UTC and the given name")
      }),
      it("writes a file that reads back as a migration", fn() {
        // Arrange
        let folder_settings =
          settings() |> folder(empty_build_folder("create_reads"))
        let assert Ok(path) =
          create_migration(folder_settings, "add_thread_index")

        // Act
        let read = read_folder_runs(folder_settings)

        // Assert
        let assert Ok(found) = read
        let assert [created] = found.migrations
        let #(instant, _) = to_unix_seconds_and_nanoseconds(created.created_at)
        read
        |> should
        |> be_ok()
        |> extract_migrations()
        |> be_equal([
          Migration(
            path: format_path(folder_settings.folder, instant),
            created_at: from_unix_seconds(instant),
            name: "add_thread_index",
            name_with_timestamp: slice(
              path,
              length(folder_settings.folder) + 1,
              31,
            ),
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
        let path = create_migration(folder_settings, "Add-Index")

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
        // Reserve the possible timestamps before the create call so a
        // clock tick between writes cannot make a duplicate test flaky.
        let #(now, _) = to_unix_seconds_and_nanoseconds(system_time())
        range(now, now + 30, Nil, fn(_, instant) {
          write_sql_file(format_path(folder_settings.folder, instant), "keep")
        })

        // Act
        let path = create_migration(folder_settings, "add_thread_index")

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
        let path = create_migration(folder_settings, "add_thread_index")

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

fn format_path(parent: String, instant: Int) -> String {
  let digits =
    from_unix_seconds(instant)
    |> to_rfc3339(seconds(0))
    |> slice(0, 19)
    |> replace("-", "")
    |> replace("T", "")
    |> replace(":", "")
  parent <> "/" <> digits <> "-add_thread_index.sql"
}
