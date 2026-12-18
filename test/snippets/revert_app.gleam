import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{revert_migration}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{folder, settings}
import dream_postgres/config.{type Config}

/// Reverts the newest applied migration of the folder `migrations` on the
/// database of `config`.
pub fn revert(
  config: Config,
  migrations: String,
) -> Result(Report, Error(MigrateError)) {
  revert_migration(postgres(config), settings() |> folder(migrations))
}
