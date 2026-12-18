//// Tests for one run of the command line: what it prints to stdout and
//// to stderr, and its exit code.

import dream_migrate/internal/cli/invocation.{Finished, run_arguments}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{command, folder, settings}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{run_setup_sql}
import fixtures/test_database.{out_of_range_port_config, with_test_database}
import snippets/migrate_app.{migrate}

pub fn tests() -> TestSuite {
  describe("a run of the command line", [
    group("what it prints and its exit code", [
      it("prints an error to stderr and exits 1 with no command", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let finished = run_arguments([], settings(), postgres(config))

        // Assert
        finished
        |> should
        |> be_equal(Finished(
          stdout: [],
          stderr: [
            "error: no command given",
            "hint: commands: migrate, status, validate, down, lock-down, unlock-down, repair, create",
          ],
          exit_code: 1,
        ))
        |> or_fail_with("Expected the error on stderr and exit code 1")
      }),
      it("prints a config that is not valid to stderr and exits 1", fn() {
        // Act
        let finished =
          run_arguments(
            ["status"],
            settings(),
            postgres(out_of_range_port_config()),
          )

        // Assert
        finished
        |> should
        |> be_equal(Finished(
          stdout: [],
          stderr: [
            "error: could not start the database pool: invalid: the config is not valid: the port 70000 is not in 1 to 65535",
          ],
          exit_code: 1,
        ))
        |> or_fail_with("Expected the config error on stderr and exit code 1")
      }),
      it("prints the result to stdout and exits 0", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let finished =
          run_arguments(
            ["migrate"],
            settings() |> folder("test/fixtures/runs/order_both"),
            postgres(config),
          )

        // Assert
        finished
        |> should
        |> be_equal(Finished(
          stdout: [
            "applied 20260101090000-create_widgets",
            "applied 20260102090000-add_widget_colors",
            "applied: 2, pending: 0",
          ],
          stderr: [],
          exit_code: 0,
        ))
        |> or_fail_with("Expected the result on stdout and exit code 0")
      }),
      it("prints a refusal with its hint to stderr and exits 1", fn() {
        use config <- with_test_database()
        // Arrange
        let _failed = migrate(config, "test/fixtures/runs/failing_index")

        // Act
        let finished =
          run_arguments(
            ["migrate"],
            settings()
              |> folder("test/fixtures/runs/failing_index")
              |> command("gleam run -m proxy/migrate --"),
            postgres(config),
          )

        // Assert
        finished
        |> should
        |> be_equal(Finished(
          stdout: [],
          stderr: [
            "error: blocked by a failed migration: 20260102090000-index_widget_parts (history row 2) ran outside a transaction and may be half applied. Fix the database, then repair the migration",
            "hint: gleam run -m proxy/migrate -- repair 20260102090000-index_widget_parts --reason \"...\"",
          ],
          exit_code: 1,
        ))
        |> or_fail_with("Expected the refusal and its hint on stderr")
      }),
      it("exits 1 when the migrations are not valid", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = migrate(config, "test/fixtures/runs/order_both")
        run_setup_sql(
          config,
          "UPDATE _migrations SET sha256 = '0000000000000000000000000000000000000000000000000000000000000000' WHERE name = 'add_widget_colors'",
        )

        // Act
        let finished =
          run_arguments(
            ["validate"],
            settings() |> folder("test/fixtures/runs/order_both"),
            postgres(config),
          )

        // Assert
        finished
        |> should
        |> be_equal(Finished(
          stdout: [
            "changed after it was applied:",
            "  20260102090000-add_widget_colors",
            "    applied sha256 0000000000000000000000000000000000000000000000000000000000000000",
            "    file now       bbe424edb4ab809df1818f137cdfc798bb216635e7120ce765dd4b9a7c824931",
            "", "blocked by: nothing",
          ],
          stderr: [],
          exit_code: 1,
        ))
        |> or_fail_with("Expected the changed file on stdout and exit code 1")
      }),
    ]),
  ])
}
