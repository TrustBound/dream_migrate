//// Tests for the settings of Dream Migrate.

import dream_migrate/settings.{
  Settings, accept_changed_files, allow_locked_down, allow_missing_down,
  allow_out_of_order, command, folder, lock_down, lock_timeout_milliseconds,
  query_timeout_milliseconds, settings, statement_timeout_milliseconds,
}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import gleam/option.{None, Some}

pub fn tests() -> TestSuite {
  describe("settings", [
    group("the default settings", [
      it(
        "reads priv/migrations, waits 60 seconds for a lock, has no deadlines, and has every option off",
        fn() {
          // Act
          let defaults = settings()

          // Assert
          defaults
          |> should
          |> be_equal(Settings(
            folder: "priv/migrations",
            lock_timeout_milliseconds: 60_000,
            statement_timeout_milliseconds: 0,
            query_timeout_milliseconds: None,
            allow_out_of_order: False,
            accept_changed_files: False,
            allow_locked_down: False,
            lock_down: False,
            allow_missing_down: False,
            command: None,
          ))
          |> or_fail_with("Expected the default settings")
        },
      ),
    ]),
    group("changing a setting", [
      it("shows the command of the app in the hints", fn() {
        // Act
        let changed = settings() |> command("gleam run -m proxy/migrate --")

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: Some("gleam run -m proxy/migrate --"),
        ))
        |> or_fail_with("Expected only command to change")
      }),
      it("reads migrations from the folder that you name", fn() {
        // Act
        let changed = settings() |> folder("db/migrations")

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "db/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected only folder to change")
      }),
      it("waits for a lock only as long as you say", fn() {
        // Act
        let changed = settings() |> lock_timeout_milliseconds(5000)

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 5000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected only lock_timeout_milliseconds to change")
      }),
      it("stops a long statement after the time you say", fn() {
        // Act
        let changed = settings() |> statement_timeout_milliseconds(900_000)

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 900_000,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with(
          "Expected only statement_timeout_milliseconds to change",
        )
      }),
      it(
        "lets the database client give up on a query after the time you say",
        fn() {
          // Act
          let changed = settings() |> query_timeout_milliseconds(1_200_000)

          // Assert
          changed
          |> should
          |> be_equal(Settings(
            folder: "priv/migrations",
            lock_timeout_milliseconds: 60_000,
            statement_timeout_milliseconds: 0,
            query_timeout_milliseconds: Some(1_200_000),
            allow_out_of_order: False,
            accept_changed_files: False,
            allow_locked_down: False,
            lock_down: False,
            allow_missing_down: False,
            command: None,
          ))
          |> or_fail_with("Expected only query_timeout_milliseconds to change")
        },
      ),
      it("lets an older migration run after newer ones", fn() {
        // Act
        let changed = settings() |> allow_out_of_order

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: True,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected only allow_out_of_order to change")
      }),
      it("lets down revert a migration whose file changed", fn() {
        // Act
        let changed = settings() |> accept_changed_files

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: True,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected only accept_changed_files to change")
      }),
      it("lets down run on a locked database", fn() {
        // Act
        let changed = settings() |> allow_locked_down

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: True,
          lock_down: False,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected only allow_locked_down to change")
      }),
      it("locks down after the migrations are applied", fn() {
        // Act
        let changed = settings() |> lock_down

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: True,
          allow_missing_down: False,
          command: None,
        ))
        |> or_fail_with("Expected only lock_down to change")
      }),
      it("reads migrations that have no down section", fn() {
        // Act
        let changed = settings() |> allow_missing_down

        // Assert
        changed
        |> should
        |> be_equal(Settings(
          folder: "priv/migrations",
          lock_timeout_milliseconds: 60_000,
          statement_timeout_milliseconds: 0,
          query_timeout_milliseconds: None,
          allow_out_of_order: False,
          accept_changed_files: False,
          allow_locked_down: False,
          lock_down: False,
          allow_missing_down: True,
          command: None,
        ))
        |> or_fail_with("Expected only allow_missing_down to change")
      }),
    ]),
  ])
}
