//// Tests for making and upgrading the tables of Dream Migrate, on the
//// PostgreSQL test server.

import dream_migrate/database.{SharedTimestamps}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{SharedTimestamp}
import dream_test/matchers.{
  be_equal, be_error, be_ok, be_some, or_fail_with, should,
}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{
  cigogne_table, read_texts, run_setup_sql, same_timestamp_row, script_table,
  with_connection_to,
}
import fixtures/plan_inputs.{day_one}
import fixtures/test_database.{with_test_database}
import matchers/be_upgrade_failed.{be_upgrade_failed}
import matchers/extract_sql_state.{extract_sql_state}

const hashes_sql = "SELECT sha256::text FROM _migrations ORDER BY id"

pub fn tests() -> TestSuite {
  describe("the tables of Dream Migrate", [
    group("a new database", [
      it("makes the table of applied migrations", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let columns =
          read_texts(
            config,
            "SELECT column_name::text FROM information_schema.columns WHERE table_name = '_migrations' ORDER BY ordinal_position",
          )

        // Assert
        columns
        |> should
        |> be_equal(["id", "name", "sha256", "createdat", "appliedat"])
        |> or_fail_with("Expected the columns of _migrations")
      }),
      it("lets no timestamp be applied twice", fn() {
        use config <- with_test_database()
        // Arrange
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let keys =
          read_texts(
            config,
            "SELECT conname::text FROM pg_constraint WHERE conrelid = '_migrations'::regclass AND contype = 'u'",
          )

        // Assert
        keys
        |> should
        |> be_equal(["_migrations_created_at_unique"])
        |> or_fail_with("Expected the unique key on createdAt")
      }),
      it("can make the tables again without a change", fn() {
        use config <- with_test_database()
        // Arrange
        let _first = with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let second = with_connection_to(config, postgres(config).upgrade_tables)

        // Assert
        second
        |> should
        |> be_ok()
        |> be_equal(Nil)
        |> or_fail_with("Expected the second upgrade to succeed")
      }),
    ]),
    group("a database that cigogne or the deploy script used", [
      it("lowercases the hashes that cigogne stored", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, cigogne_table)
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let hashes = read_texts(config, hashes_sql)

        // Assert
        hashes
        |> should
        |> be_equal([
          "c23da5e0c1b53c638dfa528d71362f7a0fc36fd534f38af182a2d12504842cf7",
        ])
        |> or_fail_with("Expected the hash in lowercase")
      }),
      it("keeps the hashes that the deploy script stored", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, script_table)
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let hashes = read_texts(config, hashes_sql)

        // Assert
        hashes
        |> should
        |> be_equal([
          "c23da5e0c1b53c638dfa528d71362f7a0fc36fd534f38af182a2d12504842cf7",
        ])
        |> or_fail_with("Expected the hash as it was")
      }),
      it("names every pair of applied migrations that share a timestamp", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, cigogne_table <> same_timestamp_row)

        // Act
        let upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Assert
        upgraded
        |> should
        |> be_error()
        |> be_equal(
          SharedTimestamps([
            SharedTimestamp(created_at: day_one(), names: [
              "create_widgets", "add_widget_color",
            ]),
          ]),
        )
        |> or_fail_with("Expected the two rows of 2026-01-01 09:00:00")
      }),
      it("changes nothing when two applied migrations share a timestamp", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, cigogne_table <> same_timestamp_row)
        let _upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Act
        let hashes = read_texts(config, hashes_sql)

        // Assert
        hashes
        |> should
        |> be_equal([
          "C23DA5E0C1B53C638DFA528D71362F7A0FC36FD534F38AF182A2D12504842CF7",
          "eaa725e1761ac5561f46c2e4782426bd7579a5c0636547fccf96aebdbe9d6f69",
        ])
        |> or_fail_with("Expected both rows as they were")
      }),
      it("says what the database said when it cannot upgrade the tables", fn() {
        use config <- with_test_database()
        // Arrange
        run_setup_sql(config, "CREATE TABLE _migrations (name text)")

        // Act
        let upgraded =
          with_connection_to(config, postgres(config).upgrade_tables)

        // Assert
        upgraded
        |> should
        |> be_error()
        |> be_upgrade_failed()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("42703")
        |> or_fail_with("Expected an undefined column")
      }),
    ]),
  ])
}
