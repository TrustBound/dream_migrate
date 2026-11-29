//// Tests for checking the migrations against a PostgreSQL database.

import dream_migrate/report.{ChangedFile, SharedTimestamp, Validation}
import dream_test/matchers.{
  be_equal, be_error, be_ok, contain_string, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{
  cigogne_table, read_texts, run_setup_sql, same_timestamp_row,
}
import fixtures/plan_inputs.{day_one}
import fixtures/test_database.{closed_port_config, with_test_database}
import matchers/extract_kind_name.{extract_kind_name}
import matchers/extract_message.{extract_message}
import snippets/check_app.{check}
import snippets/migrate_app.{migrate}

pub fn tests() -> TestSuite {
  describe("checking the migrations", [
    group("what the check finds", [
      it("finds nothing wrong after every migration is applied", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/sample_migrations")

        // Act
        let validation = check(config, "test/fixtures/sample_migrations")

        // Assert
        validation
        |> should
        |> be_ok()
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
      it("finds every problem of a database that cigogne used", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, cigogne_table <> same_timestamp_row)

        // Act
        let validation = check(config, "test/fixtures/runs/crash")

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            changed: [
              ChangedFile(
                migration: "20260101090000-create_widgets",
                applied_sha256: "c23da5e0c1b53c638dfa528d71362f7a0fc36fd534f38af182a2d12504842cf7",
                file_sha256: "5699790a41c4e1c5b07435a46e8cfcab0c57da9e9fdc8f14f2ab43306aa799c1",
              ),
            ],
            missing: [],
            out_of_order: [],
            shared_timestamps: [
              SharedTimestamp(created_at: day_one(), names: [
                "create_widgets",
                "add_widget_color",
              ]),
            ],
          ),
        )
        |> or_fail_with("Expected the changed file and the shared timestamp")
      }),
      it("finds a pending migration out of order", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_newer")

        // Act
        let validation = check(config, "test/fixtures/runs/order_both")

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            ..Validation(
              changed: [],
              missing: [],
              out_of_order: [],
              shared_timestamps: [],
            ),
            out_of_order: ["20260101090000-create_widgets"],
          ),
        )
        |> or_fail_with("Expected create_widgets out of order")
      }),
      it("finds an applied migration whose file is missing", fn() {
        use config <- with_test_database()
        // Arrange
        let _applied = migrate(config, "test/fixtures/runs/order_both")

        // Act
        let validation = check(config, "test/fixtures/runs/order_newer")

        // Assert
        validation
        |> should
        |> be_ok()
        |> be_equal(
          Validation(
            ..Validation(
              changed: [],
              missing: [],
              out_of_order: [],
              shared_timestamps: [],
            ),
            missing: ["20260101090000-create_widgets"],
          ),
        )
        |> or_fail_with("Expected create_widgets missing")
      }),
    ]),
    group("a check changes nothing", [
      it("makes no history table on a database that cigogne used", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, cigogne_table <> same_timestamp_row)
        let _checked = check(config, "test/fixtures/runs/crash")

        // Act
        let tables =
          read_texts(
            config,
            "SELECT coalesce(to_regclass('_migration_history')::text, 'none')",
          )

        // Assert
        tables
        |> should
        |> be_equal(["none"])
        |> or_fail_with("Expected no history table")
      }),
      it("keeps the hashes that cigogne stored", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, cigogne_table <> same_timestamp_row)
        let _checked = check(config, "test/fixtures/runs/crash")

        // Act
        let hashes =
          read_texts(config, "SELECT sha256::text FROM _migrations ORDER BY id")

        // Assert
        hashes
        |> should
        |> be_equal([
          "C23DA5E0C1B53C638DFA528D71362F7A0FC36FD534F38AF182A2D12504842CF7",
          "eaa725e1761ac5561f46c2e4782426bd7579a5c0636547fccf96aebdbe9d6f69",
        ])
        |> or_fail_with("Expected both hashes as they were")
      }),
    ]),
    group("a check that cannot run", [
      it("says the database is unavailable when it cannot connect", fn() {
        // Arrange

        // Act
        let validation =
          check(closed_port_config(), "test/fixtures/sample_migrations")

        // Assert
        validation
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("unavailable")
        |> or_fail_with("Expected an unavailable error")
      }),
      it("says why it cannot read the applied migrations", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(
          config,
          "CREATE TABLE _migrations (name text, sha256 text, createdAt text, appliedAt text)",
        )

        // Act
        let validation = check(config, "test/fixtures/sample_migrations")

        // Assert
        validation
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("could not read the applied migrations: ")
        |> or_fail_with("Expected the read of the applied migrations to fail")
      }),
      it("says why it cannot read the migration history", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, "CREATE TABLE _migration_history (id text)")

        // Act
        let validation = check(config, "test/fixtures/sample_migrations")

        // Assert
        validation
        |> should
        |> be_error()
        |> extract_message()
        |> contain_string("could not read the migration history: ")
        |> or_fail_with("Expected the read of the history to fail")
      }),
      it("says why the folder cannot be read", fn() {
        use config <- with_test_database()
        // Arrange

        // Act
        let validation = check(config, "test/fixtures/runs/missing")

        // Assert
        validation
        |> should
        |> be_error()
        |> extract_kind_name()
        |> be_equal("failed")
        |> or_fail_with("Expected a failed error")
      }),
    ]),
  ])
}
