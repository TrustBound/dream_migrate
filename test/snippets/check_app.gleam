import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{validate_migrations}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Validation}
import dream_migrate/settings.{folder, settings}
import dream_postgres/config.{type Config}

/// Checks the migrations of the folder `migrations` against the database
/// of `config`, and changes nothing.
pub fn check(
  config: Config,
  migrations: String,
) -> Result(Validation, Error(MigrateError)) {
  validate_migrations(postgres(config), settings() |> folder(migrations))
}
