import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError, get_migration_path}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/option.{type Option}

/// The path of a Dream Migrate error, read with `get_migration_path`.
pub fn extract_migration_path(
  result: MatchResult(Error(MigrateError)),
) -> MatchResult(Option(String)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(error) -> MatchOk(get_migration_path(error))
  }
}
