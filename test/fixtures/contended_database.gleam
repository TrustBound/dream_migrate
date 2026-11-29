//// A database whose run starts a second run while it holds the migration
//// lock, so a test can see two runs contend for the lock.

import dream_errors.{type Error}
import dream_migrate/database.{type Database, Database}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/postgres/lock.{with_locked_connection}
import dream_migrate/migration.{apply_migrations}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{type Settings}
import dream_postgres/config.{type Config}
import dream_postgres/pool.{type Connection}
import gleam/erlang/process.{type Subject, send}

/// A second run of the migrations on the same database, and where to
/// send what it gave.
pub type SecondApply {
  SecondApply(
    settings: Settings,
    results: Subject(Result(Report, Error(MigrateError))),
  )
}

/// The database of `config`. Once a run on it holds the migration lock,
/// it applies the migrations with the settings of `second`, as a second
/// run, sends what that run gave, and then goes on with its own
/// migrations.
pub fn contended_database(
  config: Config,
  second: SecondApply,
) -> Database(Connection) {
  Database(..postgres(config), with_locked_connection: fn(settings, next) {
    with_locked_connection(config, settings, second_apply_then(
      _,
      config,
      second,
      next,
    ))
  })
}

fn second_apply_then(
  connection: Connection,
  config: Config,
  second: SecondApply,
  next: fn(Connection) -> a,
) -> a {
  send(second.results, apply_migrations(postgres(config), second.settings))
  next(connection)
}
