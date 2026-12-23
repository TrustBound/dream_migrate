import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import fixtures/plan_inputs.{type Folder, type Migration}

/// The migration files of a folder, in the order that they run.
pub fn extract_migrations(
  result: MatchResult(Folder),
) -> MatchResult(List(Migration)) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(folder) -> MatchOk(folder.migrations)
  }
}
