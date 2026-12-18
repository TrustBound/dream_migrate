import dream_errors.{type Error}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{repair_migration}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{settings}
import dream_postgres/config.{type Config}
import gleam/option.{Some}

/// Records that the failed index migration was fixed by hand, so the
/// next run tries it again.
pub fn repair_index(config: Config) -> Result(Nil, Error(MigrateError)) {
  repair_migration(
    postgres(config),
    settings(),
    migration: "20260102090000-index_widget_parts",
    reason: Some("dropped the half-built index by hand"),
  )
}
