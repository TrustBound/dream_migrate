import dream_migrate/error.{type FileReason}
import dream_migrate/internal/migration/file.{
  type MigrationFile, parse_migration_file,
}
import dream_test/types.{
  type MatchResult, AssertionFailure, CustomMatcherFailure, MatchFailed, MatchOk,
}
import gleam/list.{try_map}
import gleam/option.{Some}
import gleam/result.{map_error}
import gleam/string.{inspect}

/// Parses each `#(name, text)` file, and fails with the name and the
/// error of the first file that does not parse.
pub fn parse_as_migration_files(
  result: MatchResult(List(#(String, String))),
) -> MatchResult(List(MigrationFile)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(files) -> parse_files(files)
  }
}

fn parse_files(
  files: List(#(String, String)),
) -> MatchResult(List(MigrationFile)) {
  case try_map(files, parse_named_file) {
    Ok(parsed) -> MatchOk(parsed)
    Error(#(name, reason)) -> parse_failure(name, reason)
  }
}

fn parse_named_file(
  file: #(String, String),
) -> Result(MigrationFile, #(String, FileReason)) {
  let #(name, text) = file
  parse_migration_file(text)
  |> map_error(name_reason(name, _))
}

fn name_reason(name: String, reason: FileReason) -> #(String, FileReason) {
  #(name, reason)
}

fn parse_failure(name: String, reason: FileReason) -> MatchResult(a) {
  MatchFailed(AssertionFailure(
    operator: "parse_as_migration_files",
    message: "Expected every file to parse",
    payload: Some(CustomMatcherFailure(
      actual: name <> ": " <> inspect(reason),
      description: "This file does not parse",
    )),
  ))
}
