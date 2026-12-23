//// Tests for running each command of the command line and what it
//// prints to stdout.

import dream_migrate/settings.{folder, settings}
import dream_test/matchers.{
  be_equal, be_error, be_ok, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{cigogne_table, run_setup_sql, same_timestamp_row}
import fixtures/empty_build_folder.{empty_build_folder}
import fixtures/terminal.{DatabaseName, Printed, run_cli}
import fixtures/test_database.{server_config, with_named_test_database}
import matchers/extract_first_line.{extract_first_line}
import matchers/extract_kind_name.{extract_kind_name}
import snippets/migrate_app.{migrate}

const change_colors_hash_sql =
  "UPDATE _migrations SET sha256 = '0000000000000000000000000000000000000000000000000000000000000000' WHERE name = 'add_widget_colors'"

pub fn tests() -> TestSuite {
  describe("the commands of the command line", [
    group("what each command prints", [
      it("prints each applied migration, then the counts", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          run_cli(
            ["migrate"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "applied 20260101090000-create_widgets",
            "applied 20260102090000-add_widget_colors",
            "applied: 2, pending: 0",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected both migrations applied")
      }),
      it("prints each repeatable file that ran", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          run_cli(
            ["migrate"],
            settings() |> folder("test/fixtures/runs/repeatable_v1"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "applied 20260101090000-create_widget_kinds",
            "ran repeatable/1_widget_kinds",
            "applied: 1, pending: 0",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected the migration and the repeatable file")
      }),
      it("says when there is nothing to apply", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _first =
          migrate(server_config(database_name), "test/fixtures/runs/order_both")

        // Act
        let printed =
          run_cli(
            ["migrate"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: ["nothing to apply: applied: 2, pending: 0"],
          exit_code: 0,
        ))
        |> or_fail_with("Expected nothing to apply")
      }),
      it("prints who locked down and why", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          run_cli(
            ["lock-down", "--reason", "production"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> extract_first_line()
        |> contain_string(", reason \"production\")")
        |> or_fail_with("Expected the lock with its reason")
      }),
      it("says when down was already locked", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _first =
          run_cli(
            ["lock-down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Act
        let printed =
          run_cli(
            ["lock-down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: ["down: already locked, nothing was written"],
          exit_code: 0,
        ))
        |> or_fail_with("Expected already locked")
      }),
      it("applies a migration out of order when allowed", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _newer =
          migrate(
            server_config(database_name),
            "test/fixtures/runs/order_newer",
          )

        // Act
        let printed =
          run_cli(
            ["migrate", "--allow-out-of-order"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "applied 20260101090000-create_widgets",
            "applied: 2, pending: 0",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected create_widgets applied out of order")
      }),
      it("prints the status as text", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          run_cli(
            ["status"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "applied: 0, pending: 2, changed: 0, missing: 0, failed: 0",
            "",
            "pending:",
            "  20260101090000-create_widgets",
            "  20260102090000-add_widget_colors",
            "",
            "blocked by: nothing",
            "down: unlocked",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected the status text")
      }),
      it("prints only the JSON with --json", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          run_cli(
            ["status", "--json"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"pending\",\"applied_at\":null,\"out_of_order\":false,\"can_revert\":true},{\"name\":\"20260102090000-add_widget_colors\",\"kind\":\"migration\",\"state\":\"pending\",\"applied_at\":null,\"out_of_order\":false,\"can_revert\":true}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected one JSON document")
      }),
      it("says the migrations are valid, with the counts", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _first =
          migrate(server_config(database_name), "test/fixtures/runs/order_both")

        // Act
        let printed =
          run_cli(
            ["validate"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: ["valid: applied: 2, pending: 0"],
          exit_code: 0,
        ))
        |> or_fail_with("Expected valid")
      }),
      it("prints what needs attention and exits 1 when not valid", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _first =
          migrate(server_config(database_name), "test/fixtures/runs/order_both")
        run_setup_sql(server_config(database_name), change_colors_hash_sql)

        // Act
        let printed =
          run_cli(
            ["validate"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "changed after it was applied:",
            "  20260102090000-add_widget_colors",
            "    applied sha256 0000000000000000000000000000000000000000000000000000000000000000",
            "    file now       bbe424edb4ab809df1818f137cdfc798bb216635e7120ce765dd4b9a7c824931",
            "",
            "blocked by: nothing",
          ],
          exit_code: 1,
        ))
        |> or_fail_with("Expected the changed file and exit code 1")
      }),
      it("lists applied migrations that share a timestamp and exits 1", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        run_setup_sql(server_config(database_name), cigogne_table)
        run_setup_sql(server_config(database_name), same_timestamp_row)
        run_setup_sql(
          server_config(database_name),
          "UPDATE _migrations SET appliedAt = '2026-01-03 09:00:00'",
        )

        // Act
        let printed =
          run_cli(
            ["validate"],
            settings() |> folder("test/fixtures/folders/empty"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "applied, but the file is missing:",
            "  20260101090000-create_widgets (applied at 2026-01-03T09:00:00Z)",
            "  20260101090000-add_widget_color (applied at 2026-01-03T09:00:00Z)",
            "", "applied migrations that share a timestamp:",
            "  2026-01-01T09:00:00Z 20260101090000-create_widgets and 20260101090000-add_widget_color",
            "", "blocked by: nothing",
          ],
          exit_code: 1,
        ))
        |> or_fail_with("Expected the shared timestamp section and exit code 1")
      }),
      it("prints the reverted migration, then the counts", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _first =
          migrate(server_config(database_name), "test/fixtures/runs/order_both")

        // Act
        let printed =
          run_cli(
            ["down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "reverted 20260102090000-add_widget_colors",
            "applied: 1, pending: 1",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected add_widget_colors reverted")
      }),
      it("says when there is nothing to revert", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          run_cli(
            ["down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(lines: ["nothing to revert"], exit_code: 0))
        |> or_fail_with("Expected nothing to revert")
      }),
      it("reverts a changed file with --accept-changed-files", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _first =
          migrate(server_config(database_name), "test/fixtures/runs/order_both")
        run_setup_sql(server_config(database_name), change_colors_hash_sql)

        // Act
        let printed =
          run_cli(
            ["down", "--accept-changed-files"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "reverted 20260102090000-add_widget_colors",
            "applied: 1, pending: 1",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected the changed file reverted")
      }),
      it("reverts while locked with --allow-locked-down", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _applied =
          migrate(server_config(database_name), "test/fixtures/runs/order_both")
        let _locked =
          run_cli(
            ["lock-down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Act
        let printed =
          run_cli(
            ["down", "--allow-locked-down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "reverted 20260102090000-add_widget_colors",
            "applied: 1, pending: 1",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected the revert while locked")
      }),
      it("prints who unlocked down and why", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _applied =
          migrate(server_config(database_name), "test/fixtures/runs/order_both")
        let _locked =
          run_cli(
            ["lock-down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Act
        let printed =
          run_cli(
            ["unlock-down", "--reason", "staging copy of production"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> extract_first_line()
        |> contain_string(", reason \"staging copy of production\")")
        |> or_fail_with("Expected the unlock with its reason")
      }),
      it("says when down was already unlocked", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          run_cli(
            ["unlock-down"],
            settings() |> folder("test/fixtures/runs/order_both"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: ["down: already unlocked, nothing was written"],
          exit_code: 0,
        ))
        |> or_fail_with("Expected already unlocked")
      }),
      it("prints the repair and its reason", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _failed =
          migrate(
            server_config(database_name),
            "test/fixtures/runs/failing_index",
          )

        // Act
        let printed =
          run_cli(
            [
              "repair",
              "20260102090000-index_widget_parts",
              "--reason",
              "index built by hand",
            ],
            settings() |> folder("test/fixtures/runs/failing_index"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "repaired 20260102090000-index_widget_parts (reason: index built by hand)",
            "the next migrate tries it again",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected the repair lines")
      }),
      it("prints a repair without a reason", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let _failed =
          migrate(
            server_config(database_name),
            "test/fixtures/runs/failing_index",
          )

        // Act
        let printed =
          run_cli(
            ["repair", "20260102090000-index_widget_parts"],
            settings() |> folder("test/fixtures/runs/failing_index"),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> be_equal(Printed(
          lines: [
            "repaired 20260102090000-index_widget_parts",
            "the next migrate tries it again",
          ],
          exit_code: 0,
        ))
        |> or_fail_with("Expected the repair lines")
      }),
      it("prints the path of the created file", fn() {
        use database_name <- with_named_test_database()
        // Arrange
        let migrations = empty_build_folder("cli_create")

        // Act
        let printed =
          run_cli(
            ["create", "add_thread_index"],
            settings() |> folder(migrations),
            DatabaseName(database_name),
          )

        // Assert
        printed
        |> should
        |> be_ok()
        |> extract_first_line()
        |> contain_string("created build/fixtures/cli_create/")
        |> or_fail_with("Expected the created path")
      }),
      it("reports the database failure on stderr", fn() {
        use database_name <- with_named_test_database()
        // Act
        let output =
          run_cli(
            ["migrate"],
            settings() |> folder("test/fixtures/runs/failing"),
            DatabaseName(database_name),
          )

        // Assert
        output
        |> should
        |> be_error()
        |> or_fail_with("Expected stderr from the failed migration")
      }),
      it("gives back the error of the library", fn() {
        use database_name <- with_named_test_database()
        // Act
        let printed =
          migrate(server_config(database_name), "test/fixtures/runs/failing")

        // Assert
        printed
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected the error of the failed migration")
      }),
    ]),
  ])
}
