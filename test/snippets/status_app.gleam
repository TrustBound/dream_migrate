import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{folder, settings}
import dream_migrate/status.{type Status, get_status}
import dream_postgres/config.{type Config}

/// The status of the migrations of the folder `migrations` on the
/// database of `config`. It changes nothing.
pub fn status(
  config: Config,
  migrations: String,
) -> Result(Status, Error(MigrateError)) {
  get_status(postgres(config), settings() |> folder(migrations))
}
