//// Create: write a new migration file, named with its timestamp, that
//// the folder reader reads back as a migration.

import dream_errors.{type Error}
import dream_migrate/error.{
  type FolderReason, type MigrateError, BadMigrationName, FileNotWritten,
  FolderFault, MigrateError,
}
import dream_migrate/internal/error/messages.{migrate_error_to_error}
import dream_migrate/internal/migration/folder.{is_name}
import dream_migrate/internal/migration/plan.{get_timestamp_digits}
import dream_migrate/settings.{type Settings}
import gleam/bool.{guard}
import gleam/option.{Some}
import gleam/result.{map_error, replace}
import gleam/time/timestamp.{type Timestamp}

/// The text of a new migration file. Each section holds one comment,
/// which stands for its SQL.
const new_file_text =
  "--- migration:up
-- Write the SQL that applies the migration here.
--- migration:down
-- Write the SQL that reverts the migration here.
--- migration:end
"

/// Writes a new migration file named `name` with the timestamp
/// `created_at` in the folder of `settings`, and gives its path. It never
/// overwrites a file.
pub fn save_new_migration(
  settings: Settings,
  name: String,
  created_at: Timestamp,
) -> Result(String, Error(MigrateError)) {
  let path =
    settings.folder
    <> "/"
    <> get_timestamp_digits(created_at)
    <> "-"
    <> name
    <> ".sql"
  save_named_file(path, name)
  |> map_error(migrate_error_to_error)
}

fn save_named_file(path: String, name: String) -> Result(String, MigrateError) {
  use <- guard(
    !is_name(name),
    Error(create_folder_error(path, BadMigrationName)),
  )
  save_new_file(path, new_file_text)
  |> map_error(handle_write_failure(path, _))
  |> replace(path)
}

fn handle_write_failure(path: String, reason: String) -> MigrateError {
  create_folder_error(path, FileNotWritten(reason:))
}

fn create_folder_error(path: String, reason: FolderReason) -> MigrateError {
  MigrateError(path: Some(path), reason: FolderFault(reason))
}

@external(erlang, "dream_migrate_folder_ffi", "write_new_file")
fn save_new_file(path: String, text: String) -> Result(Nil, String)
