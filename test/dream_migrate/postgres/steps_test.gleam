//// Tests for running the SQL of a migration and its bookkeeping, inside
//// and outside a transaction, on the PostgreSQL test server.

import dream_migrate/database.{DeleteApplied, InsertApplied, NoBookkeeping, Step}
import dream_migrate/postgres.{postgres}
import dream_test/matchers.{be_equal, be_error, be_some, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/database_rows.{read_texts, with_upgraded_connection}
import fixtures/plan_inputs.{create_widgets, day_one, new_up_run}
import fixtures/test_database.{with_test_database}
import matchers/be_bookkeeping_failed.{be_bookkeeping_failed}
import matchers/be_section_failed.{be_section_failed}
import matchers/extract_sql_state.{extract_sql_state}

const tables_sql =
  "SELECT tablename::text FROM pg_tables WHERE tablename LIKE 'widget%' ORDER BY tablename"

const applied_sql = "SELECT name::text FROM _migrations ORDER BY createdAt"

const outcomes_sql = "SELECT outcome FROM _migration_history ORDER BY id"

const indexes_sql =
  "SELECT indexname::text FROM pg_indexes WHERE tablename = 'widgets' ORDER BY indexname"

pub fn tests() -> TestSuite {
  describe("running a migration", [
    group("inside a transaction", [
      it("applies the SQL and records the migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _ran = {
          use connection <- with_upgraded_connection(config)
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "CREATE TABLE widgets (id int)",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )
        }

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal(["create_widgets"])
        |> or_fail_with("Expected create_widgets to be recorded")
      }),
      it("says what the database said when the SQL fails", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Act
        let ran =
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "CREATE TABLE widgets (id int); SELECT 1 / 0",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )

        // Assert
        ran
        |> should
        |> be_error()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("22012")
        |> or_fail_with("Expected a division by zero")
      }),
      it("leaves no part of the SQL behind when it fails", fn() {
        use config <- with_test_database()
        // Arrange
        let _ran = {
          use connection <- with_upgraded_connection(config)
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "CREATE TABLE widgets (id int); SELECT 1 / 0",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )
        }

        // Act
        let tables = read_texts(config, tables_sql)

        // Assert
        tables
        |> should
        |> be_equal([])
        |> or_fail_with("Expected no widgets table")
      }),
      it("leaves the SQL out when the migration cannot be recorded", fn() {
        use config <- with_test_database()
        // Arrange
        let _ran = {
          use connection <- with_upgraded_connection(config)
          let _first =
            postgres(config).run_in_transaction(
              Step(
                history_id: 1,
                sql: "SELECT 1",
                bookkeeping: insert_create_widgets(),
              ),
              connection,
            )
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "CREATE TABLE widget_colors (id int)",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )
        }

        // Act
        let tables = read_texts(config, tables_sql)

        // Assert
        tables
        |> should
        |> be_equal([])
        |> or_fail_with("Expected no widget_colors table")
      }),
      it("deletes the record of a reverted migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _ran = {
          use connection <- with_upgraded_connection(config)
          let _up =
            postgres(config).run_in_transaction(
              Step(
                history_id: 1,
                sql: "CREATE TABLE widgets (id int)",
                bookkeeping: insert_create_widgets(),
              ),
              connection,
            )
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "DROP TABLE widgets",
              bookkeeping: DeleteApplied(day_one()),
            ),
            connection,
          )
        }

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal([])
        |> or_fail_with("Expected no applied migration")
      }),
      it("records nothing for a repeatable file", fn() {
        use config <- with_test_database()
        // Arrange
        let _ran = {
          use connection <- with_upgraded_connection(config)
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "CREATE TABLE widget_kinds (id text)",
              bookkeeping: NoBookkeeping,
            ),
            connection,
          )
        }

        // Act
        let applied = read_texts(config, applied_sql)

        // Assert
        applied
        |> should
        |> be_equal([])
        |> or_fail_with("Expected no applied migration")
      }),
    ]),
    group("outside a transaction", [
      it(
        "closes the history row as applied when the migration is recorded",
        fn() {
          use config <- with_test_database()
          // Arrange
          let _ran = {
            use connection <- with_upgraded_connection(config)
            let _table =
              postgres(config).run_in_transaction(
                Step(
                  history_id: 0,
                  sql: "CREATE TABLE widgets (id int)",
                  bookkeeping: NoBookkeeping,
                ),
                connection,
              )
            let _id = postgres(config).start_run(new_up_run(), connection)
            postgres(config).run_without_transaction(
              Step(
                history_id: 1,
                sql: "CREATE INDEX CONCURRENTLY widgets_id_index ON widgets (id)",
                bookkeeping: insert_create_widgets(),
              ),
              connection,
            )
          }

          // Act
          let outcomes = read_texts(config, outcomes_sql)

          // Assert
          outcomes
          |> should
          |> be_equal(["applied"])
          |> or_fail_with("Expected the row closed as applied")
        },
      ),
      it(
        "leaves the history row running when the migration cannot be recorded",
        fn() {
          use config <- with_test_database()
          // Arrange
          let _ran = {
            use connection <- with_upgraded_connection(config)
            let _first =
              postgres(config).run_in_transaction(
                Step(
                  history_id: 0,
                  sql: "SELECT 1",
                  bookkeeping: insert_create_widgets(),
                ),
                connection,
              )
            let _id = postgres(config).start_run(new_up_run(), connection)
            postgres(config).run_without_transaction(
              Step(
                history_id: 1,
                sql: "CREATE TABLE widgets (id int)",
                bookkeeping: insert_create_widgets(),
              ),
              connection,
            )
          }

          // Act
          let outcomes = read_texts(config, outcomes_sql)

          // Assert
          outcomes
          |> should
          |> be_equal(["running"])
          |> or_fail_with(
            "Expected the row to stay running for the run to close",
          )
        },
      ),
      it("builds an index concurrently and records the migration", fn() {
        use config <- with_test_database()
        // Arrange
        let _ran = {
          use connection <- with_upgraded_connection(config)
          let _table =
            postgres(config).run_in_transaction(
              Step(
                history_id: 1,
                sql: "CREATE TABLE widgets (id int)",
                bookkeeping: NoBookkeeping,
              ),
              connection,
            )
          postgres(config).run_without_transaction(
            Step(
              history_id: 1,
              sql: "CREATE INDEX CONCURRENTLY widgets_id_index ON widgets (id)",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )
        }

        // Act
        let indexes = read_texts(config, indexes_sql)

        // Assert
        indexes
        |> should
        |> be_equal(["widgets_id_index"])
        |> or_fail_with("Expected the index")
      }),
      it("says the SQL failed, with what the database said", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Act
        let ran =
          postgres(config).run_without_transaction(
            Step(
              history_id: 1,
              sql: "CREATE INDEX CONCURRENTLY widgets_id_index ON widgets (id)",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )

        // Assert
        ran
        |> should
        |> be_error()
        |> be_section_failed()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("42P01")
        |> or_fail_with("Expected an undefined table")
      }),
      it("refuses two statements that must each run alone, with 25001", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let _table =
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "CREATE TABLE widgets (id int)",
              bookkeeping: NoBookkeeping,
            ),
            connection,
          )

        // Act
        let ran =
          postgres(config).run_without_transaction(
            Step(
              history_id: 1,
              sql: "CREATE INDEX CONCURRENTLY widgets_a ON widgets (id); CREATE INDEX CONCURRENTLY widgets_b ON widgets (id)",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )

        // Assert
        ran
        |> should
        |> be_error()
        |> be_section_failed()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("25001")
        |> or_fail_with("Expected active_sql_transaction")
      }),
      it("says the bookkeeping failed after the SQL was applied", fn() {
        use config <- with_test_database()
        use connection <- with_upgraded_connection(config)
        // Arrange
        let _first =
          postgres(config).run_in_transaction(
            Step(
              history_id: 1,
              sql: "SELECT 1",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )

        // Act
        let ran =
          postgres(config).run_without_transaction(
            Step(
              history_id: 1,
              sql: "CREATE TABLE widgets (id int)",
              bookkeeping: insert_create_widgets(),
            ),
            connection,
          )

        // Assert
        ran
        |> should
        |> be_error()
        |> be_bookkeeping_failed()
        |> extract_sql_state()
        |> be_some()
        |> be_equal("23505")
        |> or_fail_with("Expected a unique violation in the bookkeeping")
      }),
    ]),
  ])
}

fn insert_create_widgets() {
  InsertApplied(
    name: "create_widgets",
    sha256: create_widgets().sha256,
    created_at: day_one(),
  )
}
