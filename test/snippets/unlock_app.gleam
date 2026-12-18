import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{unlock_down}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{settings}
import dream_postgres/config.{type Config}
import gleam/option.{Some}

/// Unlocks down on a copy of production that was restored for staging.
pub fn unlock_staging_copy(
  config: Config,
) -> Result(Report, Error(MigrateError)) {
  unlock_down(
    postgres(config),
    settings(),
    reason: Some("staging copy of production"),
  )
}
