//// Tests for the JSON of a status.

import dream_migrate/internal/status/json.{status_to_json}
import dream_migrate/status.{
  Applied, Changed, Entry, Failed, Locked, Migration, Missing, NeverLocked,
  Pending, Removed, Repeatable, Status, Unlocked,
}
import dream_test/matchers.{be_equal, or_fail_with, should}
import dream_test/suite.{type TestSuite}
import dream_test/unit.{describe, group, it}
import fixtures/plan_inputs.{day_one, day_three, day_two}
import gleam/option.{None, Some}

pub fn tests() -> TestSuite {
  describe("the JSON of a status", [
    group("each state and the down lock", [
      it("writes an applied migration and an unlocked database", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "20260101090000-create_widgets",
                kind: Migration,
                state: Applied,
                applied_at: Some(day_three()),
                can_revert: True,
              ),
            ],
            blocked_by: None,
            down: NeverLocked,
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"applied\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"can_revert\":true}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of an applied migration")
      }),
      it("writes both hashes of a changed migration", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "20260101090000-create_widgets",
                kind: Migration,
                state: Changed(applied_sha256: "aaaa", file_sha256: "1111"),
                applied_at: Some(day_three()),
                can_revert: True,
              ),
            ],
            blocked_by: None,
            down: NeverLocked,
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"changed\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"applied_sha256\":\"aaaa\",\"file_sha256\":\"1111\",\"can_revert\":true}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a changed migration")
      }),
      it("writes a pending repeatable file and what blocks runs", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "repeatable/1_widget_kinds",
                kind: Repeatable,
                state: Pending(out_of_order: False),
                applied_at: None,
                can_revert: False,
              ),
            ],
            blocked_by: Some("20260102090000-index_widget_parts"),
            down: NeverLocked,
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"repeatable/1_widget_kinds\",\"kind\":\"repeatable\",\"state\":\"pending\",\"applied_at\":null,\"out_of_order\":false,\"can_revert\":false}],\"blocked_by\":\"20260102090000-index_widget_parts\",\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a pending repeatable file")
      }),
      it("writes a failed migration", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "20260101090000-create_widgets",
                kind: Migration,
                state: Failed,
                applied_at: None,
                can_revert: True,
              ),
            ],
            blocked_by: None,
            down: NeverLocked,
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"failed\",\"applied_at\":null,\"can_revert\":true}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a failed migration")
      }),
      it("writes a missing migration", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "20260101090000-create_widgets",
                kind: Migration,
                state: Missing,
                applied_at: Some(day_three()),
                can_revert: False,
              ),
            ],
            blocked_by: None,
            down: NeverLocked,
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"20260101090000-create_widgets\",\"kind\":\"migration\",\"state\":\"missing\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"can_revert\":false}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a missing migration")
      }),
      it("writes a removed repeatable file", fn() {
        // Arrange
        let found =
          Status(
            migrations: [
              Entry(
                name: "repeatable/4_old_settings",
                kind: Repeatable,
                state: Removed,
                applied_at: Some(day_three()),
                can_revert: False,
              ),
            ],
            blocked_by: None,
            down: NeverLocked,
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[{\"name\":\"repeatable/4_old_settings\",\"kind\":\"repeatable\",\"state\":\"removed\",\"applied_at\":\"2026-01-03T09:00:00Z\",\"can_revert\":false}],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":null,\"at\":null,\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a removed repeatable file")
      }),
      it("writes who locked down, when and why", fn() {
        // Arrange
        let found =
          Status(
            migrations: [],
            blocked_by: None,
            down: Locked(by: "migrator", at: day_one(), reason: None),
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[],\"blocked_by\":null,\"down\":{\"locked\":true,\"by\":\"migrator\",\"at\":\"2026-01-01T09:00:00Z\",\"reason\":null}}",
        )
        |> or_fail_with("Expected the JSON of a locked database")
      }),
      it("writes who unlocked down, when and why", fn() {
        // Arrange
        let found =
          Status(
            migrations: [],
            blocked_by: None,
            down: Unlocked(
              by: "dara",
              at: day_two(),
              reason: Some("staging copy of production"),
            ),
          )

        // Act
        let document = status_to_json(found)

        // Assert
        document
        |> should
        |> be_equal(
          "{\"migrations\":[],\"blocked_by\":null,\"down\":{\"locked\":false,\"by\":\"dara\",\"at\":\"2026-01-02T09:00:00Z\",\"reason\":\"staging copy of production\"}}",
        )
        |> or_fail_with("Expected the JSON of an unlocked database")
      }),
    ]),
  ])
}
