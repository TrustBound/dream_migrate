import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{apply_migrations}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{folder, settings}
import dream_postgres/config.{type Config}

/// Applies the pending migrations of the folder `migrations` to the
/// database of `config`.
pub fn migrate(
  config: Config,
  migrations: String,
) -> Result(Report, Error(MigrateError)) {
  apply_migrations(postgres(config), settings() |> folder(migrations))
}
