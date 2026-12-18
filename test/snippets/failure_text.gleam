import dream_errors.{type Error, get_message}
import dream_migrate/error.{type MigrateError, split_hint}
import gleam/option.{None, Some}

/// The text that a developer reads for a failed migration, with the hint
/// to split the file when there is one.
pub fn failure_text(error: Error(MigrateError)) -> String {
  case split_hint(error) {
    Some(hint) -> get_message(error) <> "\n" <> hint
    None -> get_message(error)
  }
}
