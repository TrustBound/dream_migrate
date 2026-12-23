//// Tests for reading a migration folder.

import dream_migrate/error.{
  BadMigrationName, BadRepeatableName, DownSectionInRepeatable, FileFault,
  FileNotRead, FileNotText, FolderFault, FolderNotRead, InTransaction,
  MarkerOutOfPlace, MigrateError, MissingDownSection, NoTransaction,
  RepeatableWithoutTransaction, SameRepeatableNumber, SameTimestamp,
  UnexpectedFolder,
}
import dream_migrate/settings.{folder, set_missing_down_allowed, settings}
import dream_test/matchers.{
  be_equal, be_error, be_ok, have_length, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/observed_sql.{read_folder_runs}
import fixtures/plan_inputs.{Folder, Migration, Repeatable}
import fixtures/unreadable_folder.{unreadable_folder}
import gleam/option.{None, Some}
import gleam/time/timestamp.{from_unix_seconds}
import matchers/extract_cause.{extract_cause}
import matchers/extract_migrations.{extract_migrations}

pub fn tests() -> TestSuite {
  describe("migration folders", [
    group("reading a migration folder", [
      it(
        "reads migrations in timestamp order and repeatable files in number order",
        fn() {
          // Arrange
          let path = "test/fixtures/folders/good"

          // Act
          let found = read_folder_runs(settings() |> folder(path))

          // Assert
          found
          |> should
          |> be_ok()
          |> be_equal(
            Folder(
              migrations: [
                Migration(
                  path: "test/fixtures/folders/good/20260101000000-create_users.sql",
                  created_at: from_unix_seconds(1_767_225_600),
                  name: "create_users",
                  name_with_timestamp: "20260101000000-create_users",
                  sha256: "c23da5e0c1b53c638dfa528d71362f7a0fc36fd534f38af182a2d12504842cf7",
                  up: "CREATE INDEX CONCURRENTLY users_id ON users (id);",
                  down: Some("DROP INDEX users_id;"),
                  transaction: NoTransaction,
                ),
                Migration(
                  path: "test/fixtures/folders/good/20260102000000-create_notes.sql",
                  created_at: from_unix_seconds(1_767_312_000),
                  name: "create_notes",
                  name_with_timestamp: "20260102000000-create_notes",
                  sha256: "eaa725e1761ac5561f46c2e4782426bd7579a5c0636547fccf96aebdbe9d6f69",
                  up: "CREATE TABLE notes (id int);",
                  down: Some("DROP TABLE notes;"),
                  transaction: InTransaction,
                ),
              ],
              repeatables: [
                Repeatable(
                  path: "test/fixtures/folders/good/repeatable/1_widget_kinds.sql",
                  number: 1,
                  name: "1_widget_kinds",
                  sha256: "4944b6d2e7d581f1f6e85bd0726c49ad89fc6bdbf9a5b676c39319f83be9301a",
                  up: "INSERT INTO widget_kinds (id) VALUES ('gear') ON CONFLICT DO NOTHING;",
                ),
                Repeatable(
                  path: "test/fixtures/folders/good/repeatable/2_widget_sizes.sql",
                  number: 2,
                  name: "2_widget_sizes",
                  sha256: "54ccf6f6f3a31ef17df7740da815f0d51ad520a86cf4256e8178ebc7e32cd6d1",
                  up: "INSERT INTO widget_sizes (id) VALUES ('small') ON CONFLICT DO NOTHING;",
                ),
                Repeatable(
                  path: "test/fixtures/folders/good/repeatable/10_widget_colors.sql",
                  number: 10,
                  name: "10_widget_colors",
                  sha256: "d4cecc45ff4d96f112986ccb4d4c598e17e0830c443ccd8fab7bfd8f26ff422b",
                  up: "INSERT INTO widget_colors (id) VALUES ('red') ON CONFLICT DO NOTHING;",
                ),
              ],
            ),
          )
          |> or_fail_with(
            "Expected both migrations and the three repeatable files, in order, with lowercase sha256 hashes",
          )
        },
      ),
      it("reads a folder with no migrations", fn() {
        // Arrange
        let path = "test/fixtures/folders/empty"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_ok()
        |> be_equal(Folder(migrations: [], repeatables: []))
        |> or_fail_with("Expected no migrations and no repeatable files")
      }),
      it("reads every migration of an app", fn() {
        // Arrange
        let path = "test/fixtures/sample_migrations"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_migrations()
        |> have_length(6)
        |> or_fail_with("Expected the 6 sample migrations")
      }),
      it("reads a migration that cannot be reverted when that is allowed", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing_down"

        // Act
        let found =
          read_folder_runs(
            settings() |> folder(path) |> set_missing_down_allowed,
          )

        // Assert
        found
        |> should
        |> be_ok()
        |> extract_migrations()
        |> be_equal([
          Migration(
            path: "test/fixtures/folders/missing_down/20260101000000-create_notes.sql",
            created_at: from_unix_seconds(1_767_225_600),
            name: "create_notes",
            name_with_timestamp: "20260101000000-create_notes",
            sha256: "965e3fd3df0c8e81a968114bca196058fb8bcc68bedb2c27f4537a399533d58c",
            up: "CREATE TABLE notes (id int);",
            down: None,
            transaction: InTransaction,
          ),
        ])
        |> or_fail_with("Expected the migration with no down section")
      }),
    ]),
    group("refusing a migration folder", [
      it("refuses a folder that does not exist", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some("test/fixtures/folders/missing"),
          reason: FolderFault(FolderNotRead("enoent")),
        ))
        |> or_fail_with("Expected the folder to be named as not found")
      }),
      it("refuses two migrations with one timestamp, and names both", fn() {
        // Arrange
        let path = "test/fixtures/folders/same_timestamp"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/same_timestamp/20260101000000-create_users.sql",
          ),
          reason: FolderFault(SameTimestamp(
            other_path: "test/fixtures/folders/same_timestamp/20260101000000-create_notes.sql",
          )),
        ))
        |> or_fail_with("Expected both files with the timestamp 20260101000000")
      }),
      it("refuses a migration name without a timestamp", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_without_timestamp"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/name_without_timestamp/create_notes.sql",
          ),
          reason: FolderFault(BadMigrationName),
        ))
        |> or_fail_with("Expected a bad migration name")
      }),
      it("refuses a migration name with capital letters", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_with_capitals"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/name_with_capitals/20260101000000-Create_Notes.sql",
          ),
          reason: FolderFault(BadMigrationName),
        ))
        |> or_fail_with("Expected a bad migration name")
      }),
      it("refuses a migration name with a hyphen after the timestamp", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_with_hyphen"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/name_with_hyphen/20260101000000-create-notes.sql",
          ),
          reason: FolderFault(BadMigrationName),
        ))
        |> or_fail_with("Expected a bad migration name")
      }),
      it("refuses a timestamp that is not a real date", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_with_impossible_date"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/name_with_impossible_date/20261301000000-create_notes.sql",
          ),
          reason: FolderFault(BadMigrationName),
        ))
        |> or_fail_with("Expected a bad migration name")
      }),
      it("refuses a timestamp without the time of day", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_with_short_timestamp"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/name_with_short_timestamp/20260101-create_notes.sql",
          ),
          reason: FolderFault(BadMigrationName),
        ))
        |> or_fail_with("Expected a bad migration name")
      }),
      it("refuses a file that is not a .sql file", fn() {
        // Arrange
        let path = "test/fixtures/folders/name_without_sql_extension"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/name_without_sql_extension/20260101000000-create_notes.txt",
          ),
          reason: FolderFault(BadMigrationName),
        ))
        |> or_fail_with("Expected a bad migration name")
      }),
      it("refuses a migration that cannot be reverted", fn() {
        // Arrange
        let path = "test/fixtures/folders/missing_down"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/missing_down/20260101000000-create_notes.sql",
          ),
          reason: FileFault(MissingDownSection),
        ))
        |> or_fail_with("Expected a missing down section")
      }),
      it("names the file and the line of a broken migration", fn() {
        // Arrange
        let path = "test/fixtures/folders/broken_file"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/broken_file/20260101000000-create_notes.sql",
          ),
          reason: FileFault(MarkerOutOfPlace(
            line: 3,
            marker: "--- migration:up",
          )),
        ))
        |> or_fail_with("Expected the file and line 3")
      }),
      it("refuses a file that is not UTF-8 text", fn() {
        // Arrange
        let path = "test/fixtures/folders/not_text"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/not_text/20260101000000-create_notes.sql",
          ),
          reason: FolderFault(FileNotText),
        ))
        |> or_fail_with("Expected a file that is not text")
      }),
      it("refuses a file that cannot be read", fn() {
        // Arrange
        let path = unreadable_folder()

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "build/fixtures/unreadable/20260101000000-create_notes.sql",
          ),
          reason: FolderFault(FileNotRead("eacces")),
        ))
        |> or_fail_with("Expected a file that cannot be read")
      }),
      it("refuses a folder other than the repeatable folder", fn() {
        // Arrange
        let path = "test/fixtures/folders/unexpected_folder"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some("test/fixtures/folders/unexpected_folder/archive"),
          reason: FolderFault(UnexpectedFolder),
        ))
        |> or_fail_with("Expected the archive folder to be refused")
      }),
    ]),
    group("refusing a repeatable file", [
      it("refuses two repeatable files with one number, and names both", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_same_number"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/repeatable_with_same_number/repeatable/1_widget_sizes.sql",
          ),
          reason: FolderFault(SameRepeatableNumber(
            other_path: "test/fixtures/folders/repeatable_with_same_number/repeatable/1_widget_kinds.sql",
          )),
        ))
        |> or_fail_with("Expected both files with the number 1")
      }),
      it("refuses a repeatable file with SQL to revert", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_down"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/repeatable_with_down/repeatable/1_widget_kinds.sql",
          ),
          reason: FolderFault(DownSectionInRepeatable),
        ))
        |> or_fail_with("Expected a down section in a repeatable file")
      }),
      it("refuses a repeatable file name without a number", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_bad_name"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/repeatable_with_bad_name/repeatable/widget_kinds.sql",
          ),
          reason: FolderFault(BadRepeatableName),
        ))
        |> or_fail_with("Expected a bad repeatable name")
      }),
      it("refuses a repeatable file that runs outside a transaction", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_without_transaction"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/repeatable_without_transaction/repeatable/1_widget_kinds.sql",
          ),
          reason: FolderFault(RepeatableWithoutTransaction),
        ))
        |> or_fail_with("Expected a repeatable file outside a transaction")
      }),
      it("refuses a folder inside the repeatable folder", fn() {
        // Arrange
        let path = "test/fixtures/folders/repeatable_with_folder"

        // Act
        let found = read_folder_runs(settings() |> folder(path))

        // Assert
        found
        |> should
        |> be_error()
        |> extract_cause()
        |> be_equal(MigrateError(
          path: Some(
            "test/fixtures/folders/repeatable_with_folder/repeatable/old",
          ),
          reason: FolderFault(UnexpectedFolder),
        ))
        |> or_fail_with("Expected the old folder to be refused")
      }),
    ]),
  ])
}
