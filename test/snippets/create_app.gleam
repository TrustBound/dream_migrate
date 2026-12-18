import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{create_migration}
import dream_migrate/settings.{folder, settings}

/// Writes a new migration file for an index in the folder `migrations`,
/// and gives its path.
pub fn create_index_migration(
  migrations: String,
) -> Result(String, Error(MigrateError)) {
  create_migration(settings() |> folder(migrations), name: "add_thread_index")
}
