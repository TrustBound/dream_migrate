//// The kind and the message of each error of Dream Migrate.

import dream_errors.{type Error, Failed, Invalid}
import dream_migrate/error.{
  type MigrateError, type Reason, BadMigrationName, BadRepeatableName,
  DownSectionInRepeatable, EmptyDownSection, EmptyUpSection, FileNotRead,
  FileNotText, FolderNotRead, MarkerOutOfPlace, MigrationFailed,
  MissingDownSection, MissingEndMarker, MissingUpMarker,
  RepeatableWithoutTransaction, SameRepeatableNumber, SameTimestamp,
  TextAfterEndMarker, UnexpectedFolder, UnknownMarker,
}
import gleam/int.{to_string}

/// The dream_errors value of an error: `Failed` for a file or folder that
/// cannot be read, `Invalid` for every other error.
pub fn migrate_error_to_error(error: MigrateError) -> Error(MigrateError) {
  let message = error.path <> reason_message(error.reason)
  case error.reason {
    FolderNotRead(..) | FileNotRead(..) | MigrationFailed(..) ->
      Failed(message, error)
    _ -> Invalid(message, error)
  }
}

fn reason_message(reason: Reason) -> String {
  case reason {
    MissingUpMarker(line:) ->
      at_line(line, "the file needs the line --- migration:up before its SQL")
    UnknownMarker(line:, marker:) ->
      at_line(line, marker <> " is not a marker that Dream Migrate knows")
    MarkerOutOfPlace(line:, marker:) ->
      at_line(line, marker <> " is out of place")
    EmptyUpSection(line:) -> at_line(line, "the up section has no SQL")
    EmptyDownSection(line:) -> at_line(line, "the down section has no SQL")
    MissingEndMarker(line:) ->
      at_line(line, "the file ends before its --- migration:end line")
    TextAfterEndMarker(line:) ->
      at_line(line, "only blank lines may follow --- migration:end")
    FolderNotRead(reason:) -> ": the folder cannot be read (" <> reason <> ")"
    FileNotRead(reason:) -> ": the file cannot be read (" <> reason <> ")"
    FileNotText -> ": the file is not UTF-8 text"
    BadMigrationName ->
      ": a migration file is named {timestamp}-{name}.sql, for example 20260811234446-add_notes.sql"
    BadRepeatableName ->
      ": a repeatable file is named {number}_{name}.sql, for example 1_widget_kinds.sql"
    UnexpectedFolder ->
      ": a migration folder holds only migration files and the folder repeatable, which holds only files"
    SameTimestamp(other_path:) ->
      ": has the same timestamp as "
      <> other_path
      <> ", so give one of them a new timestamp"
    SameRepeatableNumber(other_path:) ->
      ": has the same number as "
      <> other_path
      <> ", so give one of them a new number"
    MigrationFailed(failure:, ..) ->
      ": the database refused the migration: " <> failure.described
    MissingDownSection -> ": the file has no --- migration:down section"
    DownSectionInRepeatable ->
      ": a repeatable file has no --- migration:down section, because it is never reverted"
    RepeatableWithoutTransaction ->
      ": a repeatable file always runs in a transaction, so its up line is --- migration:up"
  }
}

fn at_line(line: Int, message: String) -> String {
  ":" <> to_string(line) <> ": " <> message
}
