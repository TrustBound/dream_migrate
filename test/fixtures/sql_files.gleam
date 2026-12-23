//// Materialise SQL files outside the app's migrations directory.

import dream_migrate/error.{InTransaction, NoTransaction}
import dream_migrate/settings.{type Settings, folder}
import fixtures/empty_build_folder.{empty_build_folder}
import fixtures/plan_inputs.{type Folder, type Migration, type Repeatable}
import fixtures/test_database.{unique_database_name}
import gleam/list.{each}
import gleam/option.{None, Some}

pub fn write_files(input: Folder, options: Settings) -> Settings {
  let path = empty_build_folder(unique_database_name())
  each(input.migrations, write_migration(path, _))
  each(input.repeatables, write_repeatable(path, _))
  folder(options, path)
}

@external(erlang, "dream_migrate_fixture_ffi", "write_sql_file")
pub fn write_sql_file(path: String, text: String) -> Nil

fn write_migration(path: String, input: Migration) -> Nil {
  let header = format_header(input)
  let tail = case input.down {
    None -> ""
    Some(sql) -> "--- migration:down\n" <> sql <> "\n"
  }
  write_sql_file(
    path <> "/" <> input.name_with_timestamp <> ".sql",
    header <> input.up <> "\n" <> tail <> "--- migration:end\n",
  )
}

fn write_repeatable(path: String, input: Repeatable) -> Nil {
  write_sql_file(
    path <> "/repeatable/" <> input.name <> ".sql",
    "--- migration:up\n" <> input.up <> "\n--- migration:end\n",
  )
}

fn format_header(input: Migration) {
  case input.transaction {
    InTransaction -> "--- migration:up\n"
    NoTransaction -> "--- migration:up:disable_transaction\n"
  }
}
