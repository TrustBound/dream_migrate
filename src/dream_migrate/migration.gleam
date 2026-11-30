//// Runs migrations: apply them, revert the newest one, lock down and
//// unlock down, repair a failed one, check them, and create a new one.
////
//// ### Migrate the database of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/migrate_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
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
import dream_migrate/database.{type Database, type LockedConnectionFailure}
import dream_migrate/error.{type MigrateError}
import dream_migrate/internal/error/messages.{locked_connection_error}
import dream_migrate/internal/migration/create.{create_file}
import dream_migrate/internal/migration/lock_down.{lock_on}
import dream_migrate/internal/migration/repair.{repair_on}
import dream_migrate/internal/migration/revert.{revert_on}
import dream_migrate/internal/migration/run.{Session, apply_on}
import dream_migrate/internal/migration/unlock.{unlock_on}
import dream_migrate/internal/migration/validate.{check_migrations}
import dream_migrate/report.{type Report, type Validation}
import dream_migrate/settings.{type Settings}
import gleam/option.{type Option}
import gleam/result.{replace}
import gleam/time/timestamp.{system_time}

/// Applies every pending migration of the folder of `settings`, in
/// order, each in its own transaction unless its file says otherwise. The
/// run holds one connection and the migration lock. It stops at the first
/// migration that fails, and gives what ran.
///
/// ### Migrate the database of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/migrate_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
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
  database.with_locked_connection(settings, run)
  |> locked_result
}

/// Reverts the newest applied migration of the folder of `settings`. It
/// runs the down section of the file by the same path as its up section,
/// inside a transaction or outside one, removes the row of the migration
/// from `_migrations`, and logs the run as a down row. Repeatable files
/// are never reverted. It refuses while a failed migration is not
/// repaired, when the file is missing, when the file has no down section,
/// while down is locked unless the settings allow locked down, and when
/// the file changed after it was applied. With
/// `accept_changed_files` it runs a changed file, and its down row says
/// so. It reverts nothing when no migration is applied.
///
/// ### Revert the newest migration of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/revert_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/migration.{revert_migration}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/report.{type Report}
/// import dream_migrate/settings.{folder, settings}
/// import dream_postgres/config.{type Config}
///
/// /// Reverts the newest applied migration of the folder `migrations` on the
/// /// database of `config`.
/// pub fn revert(
///   config: Config,
///   migrations: String,
/// ) -> Result(Report, Error(MigrateError)) {
///   revert_migration(postgres(config), settings() |> folder(migrations))
/// }
/// ```
pub fn revert_migration(
  database: Database(connection),
  settings: Settings,
) -> Result(Report, Error(MigrateError)) {
  let run = fn(connection) {
    revert_on(Session(database:, connection:), settings)
  }
  database.with_locked_connection(settings, run)
  |> locked_result
}

/// Records that the failed run of `migration` is fixed by hand. It writes
/// one closed repair row that points at the newest failed up or down row
/// of the migration, with `reason`, and changes no other row. The next run
/// tries the migration again. It refuses a migration whose newest run did
/// not fail, and one that is repaired already.
///
/// ### Repair a failed migration <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/repair_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/migration.{repair_migration}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/settings.{settings}
/// import dream_postgres/config.{type Config}
/// import gleam/option.{Some}
///
/// /// Records that the failed index migration was fixed by hand, so the
/// /// next run tries it again.
/// pub fn repair_index(config: Config) -> Result(Nil, Error(MigrateError)) {
///   repair_migration(
///     postgres(config),
///     settings(),
///     migration: "20260102090000-index_widget_parts",
///     reason: Some("dropped the half-built index by hand"),
///   )
/// }
/// ```
pub fn repair_migration(
  database: Database(connection),
  settings: Settings,
  migration migration: String,
  reason reason: Option(String),
) -> Result(Nil, Error(MigrateError)) {
  let run = fn(connection) {
    repair_on(Session(database:, connection:), migration, reason)
  }
  database.with_locked_connection(settings, run)
  |> locked_result
  |> replace(Nil)
}

/// Locks down on this database, so that down refuses to run there, for
/// example on production. It writes one closed lock row with `reason`
/// when down is not locked, and the Report gives it: who wrote it, as the
/// database recorded, and when. It writes nothing when down is locked
/// already, and the Report has no lock change. `unlock_down` unlocks it.
///
/// ### Lock down a production database <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/lock_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/migration.{lock_down}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/report.{type Report}
/// import dream_migrate/settings.{settings}
/// import dream_postgres/config.{type Config}
/// import gleam/option.{Some}
///
/// /// Locks down on a production database, so down refuses to run there.
/// pub fn lock_production(config: Config) -> Result(Report, Error(MigrateError)) {
///   lock_down(postgres(config), settings(), reason: Some("production"))
/// }
/// ```
pub fn lock_down(
  database: Database(connection),
  settings: Settings,
  reason reason: Option(String),
) -> Result(Report, Error(MigrateError)) {
  let run = fn(connection) { lock_on(Session(database:, connection:), reason) }
  database.with_locked_connection(settings, run)
  |> locked_result
}

/// Unlocks down on this database. It writes one closed unlock row with
/// `reason` when down is locked, and the Report gives it: who wrote it,
/// as the database recorded, and when. It writes nothing when down is not
/// locked, and the Report has no lock change. `lock_down` locks it
/// again.
///
/// ### Unlock down on a restored copy <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/unlock_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/migration.{unlock_down}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/report.{type Report}
/// import dream_migrate/settings.{settings}
/// import dream_postgres/config.{type Config}
/// import gleam/option.{Some}
///
/// /// Unlocks down on a copy of production that was restored for staging.
/// pub fn unlock_staging_copy(
///   config: Config,
/// ) -> Result(Report, Error(MigrateError)) {
///   unlock_down(
///     postgres(config),
///     settings(),
///     reason: Some("staging copy of production"),
///   )
/// }
/// ```
pub fn unlock_down(
  database: Database(connection),
  settings: Settings,
  reason reason: Option(String),
) -> Result(Report, Error(MigrateError)) {
  let run = fn(connection) {
    unlock_on(Session(database:, connection:), reason)
  }
  database.with_locked_connection(settings, run)
  |> locked_result
}

/// Checks the folder of `settings` against the database, and finds every
/// problem at once: changed files, applied migrations with no file,
/// pending migrations out of order, and applied migrations that share a
/// timestamp. It holds the migration lock, reads only, and never upgrades
/// the tables, so it is safe on a database that cigogne or a script used.
/// It gives an error only when it cannot run.
///
/// ### Check the migrations of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/check_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/migration.{validate_migrations}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/report.{type Validation}
/// import dream_migrate/settings.{folder, settings}
/// import dream_postgres/config.{type Config}
///
/// /// Checks the migrations of the folder `migrations` against the database
/// /// of `config`, and changes nothing.
/// pub fn check(
///   config: Config,
///   migrations: String,
/// ) -> Result(Validation, Error(MigrateError)) {
///   validate_migrations(postgres(config), settings() |> folder(migrations))
/// }
/// ```
pub fn validate_migrations(
  database: Database(connection),
  settings: Settings,
) -> Result(Validation, Error(MigrateError)) {
  check_migrations(database, settings)
}

/// Writes a new migration file in the folder of `settings`, named with
/// the current UTC time and `name`, for example
/// `priv/migrations/20260101090000-add_thread_index.sql`, and gives its
/// path. The file has an up section and a down section, each with a
/// comment to replace with SQL. `name` is lowercase letters, digits and
/// underscores. It never overwrites a file, and it needs the folder to
/// exist.
///
/// ### Create a migration file <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/create_app.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_errors.{type Error}
/// import dream_migrate/error.{type MigrateError}
/// import dream_migrate/migration.{create_migration}
/// import dream_migrate/settings.{folder, settings}
///
/// /// Writes a new migration file for an index in the folder `migrations`,
/// /// and gives its path.
/// pub fn create_index_migration(
///   migrations: String,
/// ) -> Result(String, Error(MigrateError)) {
///   create_migration(settings() |> folder(migrations), name: "add_thread_index")
/// }
/// ```
pub fn create_migration(
  settings: Settings,
  name name: String,
) -> Result(String, Error(MigrateError)) {
  create_file(settings, name, system_time())
}

fn locked_result(
  locked: Result(Result(value, Error(MigrateError)), LockedConnectionFailure),
) -> Result(value, Error(MigrateError)) {
  case locked {
    Ok(run_result) -> run_result
    Error(failure) -> Error(locked_connection_error(failure))
  }
}
