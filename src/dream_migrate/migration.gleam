//// Runs migrations: apply them, repair a failed one, and check them.
////
//// ### Migrate the database of an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/migrate_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
////
//// ```gleam
//// import dream_errors.{type Error}
//// import dream_migrate/error.{type MigrateError}
//// import dream_migrate/migration.{apply_migrations}
//// import dream_migrate/postgres.{postgres}
//// import dream_migrate/report.{type Report}
//// import dream_migrate/settings.{folder, settings}
//// import dream_postgres/config.{type Config}
////
//// /// Applies the pending migrations of the folder `migrations` to the
//// /// database of `config`.
//// pub fn migrate(
////   config: Config,
////   migrations: String,
//// ) -> Result(Report, Error(MigrateError)) {
////   apply_migrations(postgres(config), settings() |> folder(migrations))
//// }
//// ```

import dream_errors.{type Error}
import dream_migrate/database.{type Database}
import dream_migrate/error.{type MigrateError}
import dream_migrate/error/messages.{locked_connection_error}
import dream_migrate/migration/run.{Session, apply_on}
import dream_migrate/report.{type Report}
import dream_migrate/settings.{type Settings}

/// Applies every pending migration of the folder of `settings`, in
/// order, each in its own transaction unless its file says otherwise. The
/// run holds one connection and the migration lock. It stops at the first
/// migration that fails, and gives what ran.
///
/// ### Migrate the database of an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/migrate_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/migration.{apply_migrations}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/report.{type Report}
/// import dream_migrate/settings.{folder, settings}
/// import dream_postgres/config.{type Config}
///
/// /// Applies the pending migrations of the folder `migrations` to the
/// /// database of `config`.
/// pub fn migrate(
///   config: Config,
///   migrations: String,
/// ) -> Result(Report, Error(MigrateError)) {
///   apply_migrations(postgres(config), settings() |> folder(migrations))
/// }
/// ```
pub fn apply_migrations(
  database: Database(connection),
  settings: Settings,
) -> Result(Report, Error(MigrateError)) {
  let run = fn(connection) {
    apply_on(Session(database:, connection:), settings)
  }
  case database.with_locked_connection(settings, run) {
    Ok(run_result) -> run_result
    Error(failure) -> Error(locked_connection_error(failure))
  }
}
