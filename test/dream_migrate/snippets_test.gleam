//// Tests for the code of the docs: each file of `test/snippets` that the
//// README, the guides and the doc comments show.

import dream_errors.{Failed, Invalid, NotFound}
import dream_migrate/error.{
  BadMigrationName, InTransaction, MarkerOutOfPlace, MigrateError, NoTransaction,
}
import dream_test/matchers.{be_equal, be_none, be_some, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/failed_migration.{failed_migration}
import snippets/failed_sql_state.{failed_sql_state}
import snippets/failure_text.{failure_text}
import snippets/fault_location.{fault_location}

pub fn tests() -> TestSuite {
  describe("the code of the docs", [
    group("finding where a migration needs a fix", [
      it("gives the file and the line of a broken file", fn() {
        // Arrange
        let error =
          Invalid(
            "priv/migrations/20260101000000-add_notes.sql:3: --- migration:up is out of place",
            MigrateError(
              path: "priv/migrations/20260101000000-add_notes.sql",
              reason: MarkerOutOfPlace(line: 3, marker: "--- migration:up"),
            ),
          )

        // Act
        let location = fault_location(error)

        // Assert
        location
        |> should
        |> be_equal("priv/migrations/20260101000000-add_notes.sql line 3")
        |> or_fail_with("Expected the file and line 3")
      }),
      it("gives the file of a fault that has no line", fn() {
        // Arrange
        let error =
          Invalid(
            "priv/migrations/add_notes.sql: a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql",
            MigrateError(
              path: "priv/migrations/add_notes.sql",
              reason: BadMigrationName,
            ),
          )

        // Act
        let location = fault_location(error)

        // Assert
        location
        |> should
        |> be_equal("priv/migrations/add_notes.sql")
        |> or_fail_with("Expected the file only")
      }),
      it("says so when an error has no migration file", fn() {
        // Arrange
        let error = NotFound("no migration named add_notes")

        // Act
        let location = fault_location(error)

        // Assert
        location
        |> should
        |> be_equal("no migration file")
        |> or_fail_with("Expected no migration file")
      }),
    ]),
    group("reading the SQLSTATE of a failed migration", [
      it("gives the SQLSTATE that the database sent", fn() {
        // Arrange
        let error = Failed("refused", failed_migration(InTransaction, "23505"))

        // Act
        let sql_state = failed_sql_state(error)

        // Assert
        sql_state
        |> should
        |> be_some()
        |> be_equal("23505")
        |> or_fail_with("Expected the SQLSTATE 23505")
      }),
      it("gives no SQLSTATE for an error that the database did not send", fn() {
        // Arrange
        let error = NotFound("no migration named add_notes")

        // Act
        let sql_state = failed_sql_state(error)

        // Assert
        sql_state
        |> should
        |> be_none()
        |> or_fail_with("Expected no SQLSTATE")
      }),
    ]),
    group("showing the split hint with the message", [
      it("adds the split hint after the message", fn() {
        // Arrange
        let error = Failed("refused", failed_migration(NoTransaction, "25001"))

        // Act
        let text = failure_text(error)

        // Assert
        text
        |> should
        |> be_equal(
          "refused\nThis file runs outside a transaction and holds more than one statement. Put each statement in its own file.",
        )
        |> or_fail_with("Expected the message and the split hint")
      }),
      it("shows only the message when there is no hint", fn() {
        // Arrange
        let error = Failed("refused", failed_migration(InTransaction, "23505"))

        // Act
        let text = failure_text(error)

        // Assert
        text
        |> should
        |> be_equal("refused")
        |> or_fail_with("Expected the message only")
      }),
    ]),
  ])
}
