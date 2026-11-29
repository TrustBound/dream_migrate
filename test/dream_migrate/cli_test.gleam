//// Tests for the command line of an app, run in a new BEAM: what it
//// prints to stdout and to stderr, and the exit code the shell sees.

import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, it}
import dream_test/vm.{Halted, VmOutcome}
import fixtures/command_line.{CommandLineRun, run_in_new_beam}
import fixtures/test_database.{server_config, with_named_test_database}
import gleam/result.{try}
import snippets/migrate_app.{migrate}

pub fn tests() -> TestSuite {
  describe("the command line of an app", [
    it("prints the result to stdout and exits 0", fn() {
      use database_name <- with_named_test_database()
      // Arrange
      let command_line_run =
        CommandLineRun(database_name:, folder: "test/fixtures/runs/order_both")

      // Act
      use outcome <- try(run_in_new_beam(["migrate"], command_line_run))

      // Assert
      outcome
      |> should
      |> be_equal(VmOutcome(
        ending: Halted,
        exit_code: 0,
        stdout: "applied 20260101090000-create_widgets\napplied 20260102090000-add_widget_colors\napplied: 2, pending: 0\n",
        stderr: "",
      ))
      |> or_fail_with("Expected the result on stdout and exit code 0")
    }),
    it("prints a refusal to stderr and exits 1", fn() {
      use database_name <- with_named_test_database()
      // Arrange
      let migrations = "test/fixtures/runs/failing_index"
      let _failed = migrate(server_config(database_name), migrations)
      let command_line_run = CommandLineRun(database_name:, folder: migrations)

      // Act
      use outcome <- try(run_in_new_beam(["migrate"], command_line_run))

      // Assert
      outcome
      |> should
      |> be_equal(VmOutcome(
        ending: Halted,
        exit_code: 1,
        stdout: "",
        stderr: "error: blocked by a failed migration: 20260102090000-index_widget_parts (history row 2) ran outside a transaction and may be half applied. Fix the database, then repair the migration\nhint: repair 20260102090000-index_widget_parts --reason \"...\"\n",
      ))
      |> or_fail_with("Expected the refusal on stderr and exit code 1")
    }),
    it("prints an argument error to stderr and exits 1", fn() {
      // Arrange
      let command_line_run =
        CommandLineRun(
          database_name: "dream_test",
          folder: "test/fixtures/runs/order_both",
        )

      // Act
      use outcome <- try(run_in_new_beam(["migrate", "now"], command_line_run))

      // Assert
      outcome
      |> should
      |> be_equal(VmOutcome(
        ending: Halted,
        exit_code: 1,
        stdout: "",
        stderr: "error: migrate does not take now\nhint: migrate takes: --lock-down, --allow-out-of-order\n",
      ))
      |> or_fail_with("Expected the argument error on stderr and exit code 1")
    }),
  ])
}
