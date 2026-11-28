//// The migration files of a made-up widget shop, as test data.

const folder = "test/fixtures/sample_migrations"

/// The name and the text of each migration file, in name order.
pub fn sample_migration_files() -> List(#(String, String)) {
  read_sql_files(folder)
}

/// The text of one migration file, by its file name.
pub fn sample_migration_file(name: String) -> String {
  read_text_file(folder <> "/" <> name)
}

@external(erlang, "dream_migrate_fixture_ffi", "read_sql_files")
fn read_sql_files(folder: String) -> List(#(String, String))

@external(erlang, "dream_migrate_fixture_ffi", "read_text_file")
fn read_text_file(path: String) -> String
