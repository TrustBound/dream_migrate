import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{lock_down}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{settings}
import dream_postgres/config.{type Config}
import gleam/option.{Some}

/// Locks down on a production database, so down refuses to run there.
pub fn lock_production(config: Config) -> Result(Report, Error(MigrateError)) {
  lock_down(postgres(config), settings(), reason: Some("production"))
}
