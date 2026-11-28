//// The errors of Dream Migrate.

import gleam/option.{type Option}

/// Everything that is known about a failure of Dream Migrate.
pub type MigrateError {
  MigrateError(
    /// The path of the file or the folder that the failure belongs to, if
    /// any.
    path: Option(String),
    /// What went wrong.
    reason: Reason,
  )
}

/// What went wrong.
pub type Reason {
  /// The file has no `--- migration:up` line before its first SQL. `line`
  /// is the first line with text, or the last line of a file with no text.
  MissingUpMarker(line: Int)
  /// A line starts with `--- migration:` but is not a marker that Dream
  /// Migrate knows.
  UnknownMarker(line: Int, marker: String)
  /// A known marker is in the wrong place, for example a second
  /// `--- migration:up` line.
  MarkerOutOfPlace(line: Int, marker: String)
  /// The up section has no SQL. `line` is the line of its marker.
  EmptyUpSection(line: Int)
  /// The down section has no SQL. `line` is the line of its marker.
  EmptyDownSection(line: Int)
  /// The file ends before its `--- migration:end` line. `line` is the last
  /// line of the file.
  MissingEndMarker(line: Int)
  /// The file has text after its `--- migration:end` line.
  TextAfterEndMarker(line: Int)
  /// The folder could not be listed. `reason` is the reason of the
  /// operating system, for example `"enoent"`.
  FolderNotRead(reason: String)
  /// The file could not be read. `reason` is the reason of the operating
  /// system, for example `"eacces"`.
  FileNotRead(reason: String)
  /// The file is not UTF-8 text.
  FileNotText
  /// The name of a migration file is not a timestamp, a hyphen and a name
  /// of lowercase letters, digits and underscores, ending in `.sql`, for
  /// example `20260101090000-create_widgets.sql`. The
  /// timestamp is a real UTC date and time, written `YYYYMMDDHHMMSS`.
  BadMigrationName
  /// The name of a repeatable file is not a number, an underscore and a
  /// name of lowercase letters, digits and underscores, ending in `.sql`,
  /// for example `1_widget_kinds.sql`.
  BadRepeatableName
  /// The migration folder holds a folder that is not `repeatable`, or the
  /// `repeatable` folder holds a folder.
  UnexpectedFolder
  /// Two migration files have the same timestamp. `other_path` is the
  /// file that comes first in name order.
  SameTimestamp(other_path: String)
  /// A migration file has no down section, and missing down sections are
  /// not allowed.
  MissingDownSection
  /// Two repeatable files have the same number. `other_path` is the file
  /// that comes first in name order.
  SameRepeatableNumber(other_path: String)
  /// A repeatable file has a down section. A repeatable file is never
  /// reverted.
  DownSectionInRepeatable
  /// A repeatable file has the up line
  /// `--- migration:up:disable_transaction`. A repeatable file always runs
  /// in its own transaction.
  RepeatableWithoutTransaction
}
