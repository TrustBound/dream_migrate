//// Reads a migration folder: its migration files in timestamp order, and
//// the repeatable files of its `repeatable` folder in number order.
////
//// A migration file is named `{timestamp}-{name}.sql`, for example
//// `20260101090000-create_widgets.sql`. A repeatable file is
//// named `{number}_{name}.sql`, for example `1_widget_kinds.sql`. Names start
//// with a dot are hidden files and are left out.

import dream_errors.{type Error}
import dream_migrate/error.{
  type FileReason, type MigrateError, type Transaction, BadMigrationName,
  BadRepeatableName, DownSectionInRepeatable, FileFault, FileNotRead,
  FileNotText, FolderFault, FolderNotRead, InTransaction, MigrateError,
  MissingDownSection, NoTransaction, RepeatableWithoutTransaction,
  SameRepeatableNumber, SameTimestamp, UnexpectedFolder,
}
import dream_migrate/internal/error/messages.{migrate_error_to_error}
import dream_migrate/internal/migration/file.{
  type MigrationFile, MigrationFile, parse_migration_file,
}
import dream_migrate/settings.{type Settings}
import gleam/bit_array.{base16_encode, to_string}
import gleam/bool.{guard}
import gleam/crypto.{Sha256, hash}
import gleam/int.{parse}
import gleam/list.{all, filter, find, map, partition, sort, try_map}
import gleam/option.{type Option, None, Some}
import gleam/order.{type Order, break_tie}
import gleam/result.{map_error, replace, replace_error, try}
import gleam/string.{
  contains, drop_end, ends_with, length, lowercase, slice, split_once,
  starts_with, to_graphemes,
}
import gleam/time/calendar.{
  type Date, type TimeOfDay, Date, TimeOfDay, is_valid_date,
  is_valid_time_of_day, month_from_int, utc_offset,
}
import gleam/time/timestamp.{type Timestamp, from_calendar}

/// The files of a migration folder.
pub type Folder {
  Folder(
    /// The migration files, in timestamp order.
    migrations: List(Migration),
    /// The files of the `repeatable` folder, in number order, then in name
    /// order.
    repeatables: List(Repeatable),
  )
}

/// A migration file.
pub type Migration {
  Migration(
    /// The path of the file.
    path: String,
    /// The timestamp of the file name, read as UTC.
    created_at: Timestamp,
    /// The name after the timestamp, without `.sql`, for example
    /// `create_widgets`.
    name: String,
    /// The file name without `.sql`, for example
    /// `20260101090000-create_widgets`. The history names a migration so.
    name_with_timestamp: String,
    /// The sha256 of the whole file, in lowercase hex.
    sha256: String,
    /// The SQL that applies the migration.
    up: String,
    /// The SQL that reverts the migration, if the file has a down section.
    down: Option(String),
    /// Whether the SQL runs inside a transaction.
    transaction: Transaction,
  )
}

/// A file of the `repeatable` folder.
pub type Repeatable {
  Repeatable(
    /// The path of the file.
    path: String,
    /// The number at the start of the file name.
    number: Int,
    /// The file name without `.sql`, for example `1_widget_kinds`.
    name: String,
    /// The sha256 of the whole file, in lowercase hex.
    sha256: String,
    /// The SQL of the file.
    up: String,
  )
}

/// One entry of a folder.
type Entry {
  Entry(name: String, is_folder: Bool)
}

const repeatable_folder = "repeatable"

const timestamp_length = 14

/// The longest name that the `name` column of `_migrations` holds.
const longest_name = 255

/// Reads the migration folder of `settings`. A migration file without a
/// down section is refused, unless the settings allow missing down
/// sections.
pub fn read_folder(settings: Settings) -> Result(Folder, Error(MigrateError)) {
  read_folder_files(settings.folder, settings.allow_missing_down)
  |> map_error(migrate_error_to_error)
}

fn read_folder_files(
  path: String,
  allow_missing_down: Bool,
) -> Result(Folder, MigrateError) {
  use entries <- try(list_entries(path))
  let #(folders, files) = partition(entries, is_folder)
  use repeatables <- try(read_subfolders(path, folders))
  use migrations <- try(
    try_map(files, read_migration(path, _, allow_missing_down)),
  )
  use migrations <- try(check_timestamps(sort(migrations, by_timestamp)))
  Ok(Folder(migrations:, repeatables:))
}

fn is_folder(entry: Entry) -> Bool {
  entry.is_folder
}

fn list_entries(path: String) -> Result(List(Entry), MigrateError) {
  use entries <- try(
    list_folder(path)
    |> map_error(folder_not_read(path, _)),
  )
  entries
  |> map(to_entry)
  |> filter(is_visible)
  |> sort(by_name)
  |> Ok
}

fn folder_not_read(path: String, reason: String) -> MigrateError {
  MigrateError(path: Some(path), reason: FolderFault(FolderNotRead(reason)))
}

fn to_entry(entry: #(String, Bool)) -> Entry {
  Entry(name: entry.0, is_folder: entry.1)
}

fn is_visible(entry: Entry) -> Bool {
  !starts_with(entry.name, ".")
}

fn by_name(one: Entry, other: Entry) -> Order {
  string.compare(one.name, other.name)
}

fn read_subfolders(
  path: String,
  folders: List(Entry),
) -> Result(List(Repeatable), MigrateError) {
  case filter(folders, is_not_repeatable_folder) {
    [Entry(name:, ..), ..] -> Error(unexpected_folder(path <> "/" <> name))
    [] -> read_repeatable_folder_if_any(path, folders)
  }
}

fn is_not_repeatable_folder(entry: Entry) -> Bool {
  entry.name != repeatable_folder
}

fn read_repeatable_folder_if_any(
  path: String,
  folders: List(Entry),
) -> Result(List(Repeatable), MigrateError) {
  case folders {
    [] -> Ok([])
    [_, ..] -> read_repeatable_folder(path <> "/" <> repeatable_folder)
  }
}

fn unexpected_folder(path: String) -> MigrateError {
  MigrateError(path: Some(path), reason: FolderFault(UnexpectedFolder))
}

fn read_repeatable_folder(
  path: String,
) -> Result(List(Repeatable), MigrateError) {
  use entries <- try(list_entries(path))
  use <- refuse_folders(path, entries)
  use repeatables <- try(try_map(entries, read_repeatable(path, _)))
  check_numbers(sort(repeatables, by_number))
}

fn refuse_folders(
  path: String,
  entries: List(Entry),
  next: fn() -> Result(List(Repeatable), MigrateError),
) -> Result(List(Repeatable), MigrateError) {
  case find(entries, is_folder) {
    Ok(Entry(name:, ..)) -> Error(unexpected_folder(path <> "/" <> name))
    Error(Nil) -> next()
  }
}

fn read_migration(
  folder: String,
  entry: Entry,
  allow_missing_down: Bool,
) -> Result(Migration, MigrateError) {
  let path = folder <> "/" <> entry.name
  use #(created_at, name) <- try(
    migration_name_parts(entry.name)
    |> replace_error(MigrateError(
      path: Some(path),
      reason: FolderFault(BadMigrationName),
    )),
  )
  use #(file, sha256) <- try(read_migration_file(path))
  use down <- try(down_sql(path, file, allow_missing_down))
  Ok(Migration(
    path:,
    created_at:,
    name:,
    name_with_timestamp: drop_end(entry.name, 4),
    sha256:,
    up: file.up,
    down:,
    transaction: file.transaction,
  ))
}

fn down_sql(
  path: String,
  file: MigrationFile,
  allow_missing_down: Bool,
) -> Result(Option(String), MigrateError) {
  case file.down, allow_missing_down {
    Some(down), _ -> Ok(Some(down))
    None, True -> Ok(None)
    None, False ->
      Error(MigrateError(
        path: Some(path),
        reason: FileFault(MissingDownSection),
      ))
  }
}

fn read_repeatable(
  folder: String,
  entry: Entry,
) -> Result(Repeatable, MigrateError) {
  let path = folder <> "/" <> entry.name
  use #(number, name) <- try(
    repeatable_name_parts(entry.name)
    |> replace_error(MigrateError(
      path: Some(path),
      reason: FolderFault(BadRepeatableName),
    )),
  )
  use #(file, sha256) <- try(read_migration_file(path))
  use up <- try(repeatable_sql(path, file))
  Ok(Repeatable(path:, number:, name:, sha256:, up:))
}

fn repeatable_sql(
  path: String,
  file: MigrationFile,
) -> Result(String, MigrateError) {
  case file {
    MigrationFile(down: Some(..), ..) ->
      Error(MigrateError(
        path: Some(path),
        reason: FolderFault(DownSectionInRepeatable),
      ))
    MigrationFile(transaction: NoTransaction, ..) ->
      Error(MigrateError(
        path: Some(path),
        reason: FolderFault(RepeatableWithoutTransaction),
      ))
    MigrationFile(up:, down: None, transaction: InTransaction) -> Ok(up)
  }
}

/// Reads and parses a file, then gives its sections with its sha256.
fn read_migration_file(
  path: String,
) -> Result(#(MigrationFile, String), MigrateError) {
  use bytes <- try(
    read_file(path)
    |> map_error(file_not_read(path, _)),
  )
  use text <- try(
    to_string(bytes)
    |> replace_error(MigrateError(
      path: Some(path),
      reason: FolderFault(FileNotText),
    )),
  )
  use file <- try(
    parse_migration_file(text)
    |> map_error(file_reason(path, _)),
  )
  Ok(#(file, sha256(bytes)))
}

fn file_not_read(path: String, reason: String) -> MigrateError {
  MigrateError(path: Some(path), reason: FolderFault(FileNotRead(reason)))
}

fn file_reason(path: String, reason: FileReason) -> MigrateError {
  MigrateError(path: Some(path), reason: FileFault(reason))
}

fn sha256(bytes: BitArray) -> String {
  hash(Sha256, bytes)
  |> base16_encode
  |> lowercase
}

/// Splits `20260101090000-create_widgets.sql` into its
/// timestamp and its name.
fn migration_name_parts(
  file_name: String,
) -> Result(#(Timestamp, String), Nil) {
  use stem <- try(sql_stem(file_name))
  use #(timestamp, name) <- try(split_once(stem, "-"))
  use created_at <- try(parse_created_at(timestamp))
  use <- guard(!is_name(name), Error(Nil))
  Ok(#(created_at, name))
}

/// Splits `1_widget_kinds.sql` into its number and its name without `.sql`.
fn repeatable_name_parts(file_name: String) -> Result(#(Int, String), Nil) {
  use stem <- try(sql_stem(file_name))
  use #(digits, rest) <- try(split_once(stem, "_"))
  use <- guard(!is_digits(digits), Error(Nil))
  use <- guard(!is_name(rest), Error(Nil))
  use number <- try(parse(digits))
  Ok(#(number, stem))
}

fn sql_stem(file_name: String) -> Result(String, Nil) {
  case ends_with(file_name, ".sql") {
    True -> Ok(drop_end(file_name, 4))
    False -> Error(Nil)
  }
}

/// Whether `name` is the name part of a migration file: lowercase
/// letters, digits and underscores, at most 255 of them.
pub fn is_name(name: String) -> Bool {
  name != ""
  && length(name) <= longest_name
  && all(to_graphemes(name), is_name_character)
}

fn is_name_character(character: String) -> Bool {
  is_digit(character) || is_lowercase_letter(character) || character == "_"
}

fn is_lowercase_letter(character: String) -> Bool {
  contains("abcdefghijklmnopqrstuvwxyz", character)
}

fn is_digit(character: String) -> Bool {
  contains("0123456789", character)
}

fn is_digits(text: String) -> Bool {
  text != "" && all(to_graphemes(text), is_digit)
}

/// Reads `YYYYMMDDHHMMSS`, a real date and time in UTC.
fn parse_created_at(text: String) -> Result(Timestamp, Nil) {
  use <- guard(length(text) != timestamp_length, Error(Nil))
  use <- guard(!is_digits(text), Error(Nil))
  use #(date, time) <- try(date_and_time(text))
  use <- guard(!is_valid_date(date), Error(Nil))
  use <- guard(!is_valid_time_of_day(time), Error(Nil))
  Ok(from_calendar(date, time, utc_offset))
}

fn date_and_time(digits: String) -> Result(#(Date, TimeOfDay), Nil) {
  use year <- try(parse(slice(digits, 0, 4)))
  use month <- try(parse(slice(digits, 4, 2)))
  use month <- try(month_from_int(month))
  use day <- try(parse(slice(digits, 6, 2)))
  use hours <- try(parse(slice(digits, 8, 2)))
  use minutes <- try(parse(slice(digits, 10, 2)))
  use seconds <- try(parse(slice(digits, 12, 2)))
  Ok(#(Date(year, month, day), TimeOfDay(hours, minutes, seconds, 0)))
}

fn by_timestamp(one: Migration, other: Migration) -> Order {
  timestamp.compare(one.created_at, other.created_at)
}

fn by_number(one: Repeatable, other: Repeatable) -> Order {
  int.compare(one.number, other.number)
  |> break_tie(string.compare(one.name, other.name))
}

/// Refuses two migration files with one timestamp. The list is in
/// timestamp order.
fn check_timestamps(
  migrations: List(Migration),
) -> Result(List(Migration), MigrateError) {
  case migrations {
    [first, second, ..] if first.created_at == second.created_at ->
      Error(MigrateError(
        path: Some(second.path),
        reason: FolderFault(SameTimestamp(other_path: first.path)),
      ))
    [_, ..rest] -> check_timestamps(rest) |> replace(migrations)
    [] -> Ok([])
  }
}

/// Refuses two repeatable files with one number. The list is in number
/// order.
fn check_numbers(
  repeatables: List(Repeatable),
) -> Result(List(Repeatable), MigrateError) {
  case repeatables {
    [first, second, ..] if first.number == second.number ->
      Error(MigrateError(
        path: Some(second.path),
        reason: FolderFault(SameRepeatableNumber(other_path: first.path)),
      ))
    [_, ..rest] -> check_numbers(rest) |> replace(repeatables)
    [] -> Ok([])
  }
}

@external(erlang, "dream_migrate_folder_ffi", "list_folder")
fn list_folder(path: String) -> Result(List(#(String, Bool)), String)

@external(erlang, "dream_migrate_folder_ffi", "read_file")
fn read_file(path: String) -> Result(BitArray, String)
