import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError, split_hint}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/option.{type Option}

/// The split hint of an error, read with `split_hint`.
pub fn extract_split_hint(
  result: MatchResult(Error(MigrateError)),
) -> MatchResult(Option(String)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(split_hint(error))
  }
}
