//// The migration folders that the status tests read, and the applied
//// rows of their files, with the real sha256 of each file.

import dream_migrate/database.{type AppliedMigration, AppliedMigration}
import fixtures/plan_inputs.{day_one, day_three, day_two}

/// `20260101090000-create_widgets` only.
pub const create_widgets_folder = "test/fixtures/status/create_widgets"

/// `20260101090000-create_widgets` and `20260102090000-add_widget_color`.
pub const both_folder = "test/fixtures/status/both"

/// `20260101090000-create_widgets` with no down section.
pub const without_down_folder = "test/fixtures/status/without_down"

/// `20260102090000-add_widget_color` only.
pub const add_widget_color_folder = "test/fixtures/status/add_widget_color"

/// `20260101090000-create_widgets` and the repeatable file
/// `1_widget_kinds`.
pub const with_repeatable_folder = "test/fixtures/status/with_repeatable"

/// The repeatable file `1_widget_kinds` only.
pub const repeatable_only_folder = "test/fixtures/status/repeatable_only"

/// A folder with no migration and no repeatable file.
pub const empty_folder = "test/fixtures/folders/empty"

/// The sha256 of the file of `create_widgets`.
pub const create_widgets_sha256 =
  "261d1ad5a886f2c76acf5cfcf874c893ea0af0377b67c32a26dc9806f0d67e35"

/// The sha256 of the repeatable file `1_widget_kinds`.
pub const widget_kinds_sha256 =
  "4944b6d2e7d581f1f6e85bd0726c49ad89fc6bdbf9a5b676c39319f83be9301a"

/// The `_migrations` row of `create_widgets`, applied on day three.
pub fn applied_create_widgets() -> AppliedMigration {
  AppliedMigration(
    name: "create_widgets",
    sha256: create_widgets_sha256,
    created_at: day_one(),
    applied_at: day_three(),
  )
}

/// The `_migrations` row of `add_widget_color`, applied on day three.
pub fn applied_add_widget_color() -> AppliedMigration {
  AppliedMigration(
    name: "add_widget_color",
    sha256: "c3ffe34260e03fe770872d9a6588da08bb8ef9dec7377b32e9460e8d26dc3743",
    created_at: day_two(),
    applied_at: day_three(),
  )
}
