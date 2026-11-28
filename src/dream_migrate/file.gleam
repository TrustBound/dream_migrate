//// Reads the text of a migration file into its sections.
////
//// A migration file starts with the line `--- migration:up`, then the SQL
//// that applies the migration. The line `--- migration:down` and the SQL
//// that reverts it may follow. The line `--- migration:end` closes the
//// file. The up line `--- migration:up:disable_transaction` marks a file
//// that runs outside a transaction. Only blank lines may come before the
//// up line and after the end line.

import dream_migrate/error.{
  type Reason, EmptyDownSection, EmptyUpSection, MarkerOutOfPlace,
  MissingEndMarker, MissingUpMarker, TextAfterEndMarker, UnknownMarker,
}
import gleam/list.{reverse}
import gleam/option.{type Option, None, Some}
import gleam/result.{try}
import gleam/string.{drop_end, ends_with, join, split, starts_with, trim}

/// The sections of a migration file.
pub type MigrationFile {
  MigrationFile(
    /// The SQL that applies the migration.
    up: String,
    /// The SQL that reverts the migration, if the file has a down section.
    down: Option(String),
    /// Whether the SQL runs inside a transaction.
    transaction: Transaction,
  )
}

/// Whether the SQL of a migration runs inside a transaction.
pub type Transaction {
  /// The SQL runs inside one transaction. This is the default.
  InTransaction
  /// The SQL runs outside a transaction. The up line of the file is
  /// `--- migration:up:disable_transaction`.
  NoTransaction
}

const up_marker = "--- migration:up"

const no_transaction_up_marker = "--- migration:up:disable_transaction"

const down_marker = "--- migration:down"

const end_marker = "--- migration:end"

const marker_prefix = "--- migration:"

/// One line of a migration file.
type Line {
  UpLine(transaction: Transaction)
  DownLine
  EndLine
  OtherMarkerLine(marker: String)
  BlankLine(text: String)
  SqlLine(text: String)
}

/// The up section while it is read.
type UpSection {
  UpSection(marker_line: Int, transaction: Transaction, lines: List(String))
}

/// The down section while it is read.
type DownSection {
  DownSection(
    marker_line: Int,
    transaction: Transaction,
    up: String,
    lines: List(String),
  )
}

/// How far the reading of a file has come.
type Stage {
  BeforeUp
  InUp(section: UpSection)
  InDown(section: DownSection)
  AfterEnd(file: MigrationFile)
}

/// Reads the text of a migration file into its sections. The error names
/// what is wrong and the line where it is, counted from 1.
pub fn parse_migration_file(text: String) -> Result(MigrationFile, Reason) {
  text
  |> file_lines
  |> read_lines(1, BeforeUp)
}

fn file_lines(text: String) -> List(String) {
  case ends_with(text, "\n") {
    True -> split(drop_end(text, 1), "\n")
    False -> split(text, "\n")
  }
}

fn read_lines(
  lines: List(String),
  number: Int,
  stage: Stage,
) -> Result(MigrationFile, Reason) {
  case lines {
    [] -> finish(stage, number - 1)
    [line, ..rest] -> {
      use next_stage <- try(read_line(stage, classify_line(line), number))
      read_lines(rest, number + 1, next_stage)
    }
  }
}

fn classify_line(text: String) -> Line {
  case trim(text) {
    "" -> BlankLine(text)
    trimmed if trimmed == up_marker -> UpLine(InTransaction)
    trimmed if trimmed == no_transaction_up_marker -> UpLine(NoTransaction)
    trimmed if trimmed == down_marker -> DownLine
    trimmed if trimmed == end_marker -> EndLine
    trimmed -> classify_other_line(text, trimmed)
  }
}

fn classify_other_line(text: String, trimmed: String) -> Line {
  case starts_with(trimmed, marker_prefix) {
    True -> OtherMarkerLine(trimmed)
    False -> SqlLine(text)
  }
}

fn read_line(stage: Stage, line: Line, number: Int) -> Result(Stage, Reason) {
  case stage {
    BeforeUp -> read_line_before_up(line, number)
    InUp(section) -> read_line_in_up(section, line, number)
    InDown(section) -> read_line_in_down(section, line, number)
    AfterEnd(file) -> read_line_after_end(file, line, number)
  }
}

fn read_line_before_up(line: Line, number: Int) -> Result(Stage, Reason) {
  case line {
    BlankLine(..) -> Ok(BeforeUp)
    UpLine(transaction) -> Ok(InUp(UpSection(number, transaction, [])))
    OtherMarkerLine(marker) -> Error(UnknownMarker(number, marker))
    DownLine | EndLine | SqlLine(..) -> Error(MissingUpMarker(number))
  }
}

fn read_line_in_up(
  section: UpSection,
  line: Line,
  number: Int,
) -> Result(Stage, Reason) {
  case line {
    BlankLine(text) | SqlLine(text) ->
      Ok(InUp(UpSection(..section, lines: [text, ..section.lines])))
    DownLine -> start_down_section(section, number)
    EndLine -> end_without_down_section(section)
    UpLine(..) -> Error(MarkerOutOfPlace(number, up_marker))
    OtherMarkerLine(marker) -> Error(UnknownMarker(number, marker))
  }
}

fn start_down_section(
  section: UpSection,
  number: Int,
) -> Result(Stage, Reason) {
  use up <- try(up_sql(section))
  Ok(InDown(DownSection(number, section.transaction, up, [])))
}

fn end_without_down_section(section: UpSection) -> Result(Stage, Reason) {
  use up <- try(up_sql(section))
  Ok(AfterEnd(MigrationFile(up:, down: None, transaction: section.transaction)))
}

fn up_sql(section: UpSection) -> Result(String, Reason) {
  case section_sql(section.lines) {
    "" -> Error(EmptyUpSection(section.marker_line))
    sql -> Ok(sql)
  }
}

fn read_line_in_down(
  section: DownSection,
  line: Line,
  number: Int,
) -> Result(Stage, Reason) {
  case line {
    BlankLine(text) | SqlLine(text) ->
      Ok(InDown(DownSection(..section, lines: [text, ..section.lines])))
    EndLine -> end_down_section(section)
    UpLine(..) -> Error(MarkerOutOfPlace(number, up_marker))
    DownLine -> Error(MarkerOutOfPlace(number, down_marker))
    OtherMarkerLine(marker) -> Error(UnknownMarker(number, marker))
  }
}

fn end_down_section(section: DownSection) -> Result(Stage, Reason) {
  case section_sql(section.lines) {
    "" -> Error(EmptyDownSection(section.marker_line))
    down ->
      Ok(
        AfterEnd(MigrationFile(
          up: section.up,
          down: Some(down),
          transaction: section.transaction,
        )),
      )
  }
}

fn read_line_after_end(
  file: MigrationFile,
  line: Line,
  number: Int,
) -> Result(Stage, Reason) {
  case line {
    BlankLine(..) -> Ok(AfterEnd(file))
    UpLine(..) | DownLine | EndLine | OtherMarkerLine(..) | SqlLine(..) ->
      Error(TextAfterEndMarker(number))
  }
}

/// The SQL of a section: its lines in file order, without the blank lines
/// and spaces at its start and end.
fn section_sql(reversed_lines: List(String)) -> String {
  reversed_lines
  |> reverse
  |> join("\n")
  |> trim
}

fn finish(stage: Stage, last_line: Int) -> Result(MigrationFile, Reason) {
  case stage {
    AfterEnd(file) -> Ok(file)
    BeforeUp -> Error(MissingUpMarker(last_line))
    InUp(..) | InDown(..) -> Error(MissingEndMarker(last_line))
  }
}
