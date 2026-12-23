import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{set_down_lock}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{settings}
import dream_postgres/config.{type Config}
import gleam/option.{Some}

/// Locks down on a production database, so down refuses to run there.
pub fn lock_production(config: Config) -> Result(Report, Error(MigrateError)) {
  set_down_lock(postgres(config), settings(), reason: Some("production"))
}
