import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError, line_number, migration_path}
import gleam/int.{to_string}
import gleam/option.{Some}

/// Where a migration needs a fix, for a log line.
pub fn fault_location(error: Error(MigrateError)) -> String {
  case migration_path(error), line_number(error) {
    Some(path), Some(line) -> path <> " line " <> to_string(line)
    Some(path), _ -> path
    _, _ -> "no migration file"
  }
}
