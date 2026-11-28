import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError, line_number}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/option.{type Option}

/// The line of a Dream Migrate error, read with `line_number`.
pub fn extract_line_number(
  result: MatchResult(Error(MigrateError)),
) -> MatchResult(Option(Int)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(line_number(error))
  }
}
