//// The settings of Dream Migrate. Start from `settings()`, and change it
//// with the setters in a pipe. An on/off setter takes no value: calling it
//// turns the setting on.
////
//// ### Settings for an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/app_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
////
//// ```gleam
//// import dream_migrate/settings.{
////   type Settings, folder, lock_timeout_milliseconds, settings,
////   statement_timeout_milliseconds,
//// }
////
//// /// The settings of an app that keeps its migrations in `db/migrations`,
//// /// waits 10 seconds at most for a lock, and stops a statement after 15
//// /// minutes.
//// pub fn app_settings() -> Settings {
////   settings()
////   |> folder("db/migrations")
////   |> lock_timeout_milliseconds(10_000)
////   |> statement_timeout_milliseconds(900_000)
//// }
//// ```

import gleam/option.{type Option, None, Some}

/// How Dream Migrate reads and applies migrations.
pub type Settings {
  Settings(
    /// The migration folder.
    folder: String,
    /// How long to wait for a lock before giving up, in milliseconds.
    lock_timeout_milliseconds: Int,
    /// How long a statement may run before it is stopped, in milliseconds.
    /// `0` means no limit.
    statement_timeout_milliseconds: Int,
    /// How long the database client waits for one query, in milliseconds.
    /// `None` means the client waits as long as the server runs it.
    query_timeout_milliseconds: Option(Int),
    /// Whether a pending migration older than the newest applied one may
    /// run.
    allow_out_of_order: Bool,
    /// Whether down may revert a migration whose file changed after it was
    /// applied.
    accept_changed_files: Bool,
    /// Whether down may run while down is locked.
    allow_locked_down: Bool,
    /// Whether a run of up locks down at its start.
    lock_down: Bool,
    /// Whether a migration file may have no down section.
    allow_missing_down: Bool,
    /// The command that runs the migrations of the app, as the hints of
    /// the command line show it, for example
    /// `gleam run -m proxy/migrate --`.
    command: Option(String),
  )
}

/// The default settings: the folder `priv/migrations`, a lock timeout of
/// 60 seconds, no statement timeout, no query timeout of the client, and
/// every on/off setting off. No command is set for the hints.
///
/// ### Settings for an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/app_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, folder, lock_timeout_milliseconds, settings,
///   statement_timeout_milliseconds,
/// }
///
/// /// The settings of an app that keeps its migrations in `db/migrations`,
/// /// waits 10 seconds at most for a lock, and stops a statement after 15
/// /// minutes.
/// pub fn app_settings() -> Settings {
///   settings()
///   |> folder("db/migrations")
///   |> lock_timeout_milliseconds(10_000)
///   |> statement_timeout_milliseconds(900_000)
/// }
/// ```
pub fn settings() -> Settings {
  Settings(
    folder: "priv/migrations",
    lock_timeout_milliseconds: 60_000,
    statement_timeout_milliseconds: 0,
    query_timeout_milliseconds: None,
    allow_out_of_order: False,
    accept_changed_files: False,
    allow_locked_down: False,
    lock_down: False,
    allow_missing_down: False,
    command: None,
  )
}

/// Reads migrations from the folder at `path`.
///
/// ### Settings for an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/app_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, folder, lock_timeout_milliseconds, settings,
///   statement_timeout_milliseconds,
/// }
///
/// /// The settings of an app that keeps its migrations in `db/migrations`,
/// /// waits 10 seconds at most for a lock, and stops a statement after 15
/// /// minutes.
/// pub fn app_settings() -> Settings {
///   settings()
///   |> folder("db/migrations")
///   |> lock_timeout_milliseconds(10_000)
///   |> statement_timeout_milliseconds(900_000)
/// }
/// ```
pub fn folder(current: Settings, path: String) -> Settings {
  Settings(..current, folder: path)
}

/// Waits at most `milliseconds` for a lock before giving up.
///
/// ### Settings for an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/app_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, folder, lock_timeout_milliseconds, settings,
///   statement_timeout_milliseconds,
/// }
///
/// /// The settings of an app that keeps its migrations in `db/migrations`,
/// /// waits 10 seconds at most for a lock, and stops a statement after 15
/// /// minutes.
/// pub fn app_settings() -> Settings {
///   settings()
///   |> folder("db/migrations")
///   |> lock_timeout_milliseconds(10_000)
///   |> statement_timeout_milliseconds(900_000)
/// }
/// ```
pub fn lock_timeout_milliseconds(
  current: Settings,
  milliseconds: Int,
) -> Settings {
  Settings(..current, lock_timeout_milliseconds: milliseconds)
}

/// Stops a statement that runs longer than `milliseconds`. `0` means no
/// limit.
///
/// ### Settings for an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/app_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, folder, lock_timeout_milliseconds, settings,
///   statement_timeout_milliseconds,
/// }
///
/// /// The settings of an app that keeps its migrations in `db/migrations`,
/// /// waits 10 seconds at most for a lock, and stops a statement after 15
/// /// minutes.
/// pub fn app_settings() -> Settings {
///   settings()
///   |> folder("db/migrations")
///   |> lock_timeout_milliseconds(10_000)
///   |> statement_timeout_milliseconds(900_000)
/// }
/// ```
pub fn statement_timeout_milliseconds(
  current: Settings,
  milliseconds: Int,
) -> Settings {
  Settings(..current, statement_timeout_milliseconds: milliseconds)
}

/// Makes the database client give up on a query that takes longer than
/// `milliseconds`. Without it, the client waits as long as the server runs
/// the query.
///
/// ### Settings with a client deadline <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/client_deadline_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, query_timeout_milliseconds, settings,
/// }
///
/// /// The settings of an app whose database client gives up on a query after
/// /// 20 minutes.
/// pub fn client_deadline_settings() -> Settings {
///   settings()
///   |> query_timeout_milliseconds(1_200_000)
/// }
/// ```
pub fn query_timeout_milliseconds(
  current: Settings,
  milliseconds: Int,
) -> Settings {
  Settings(..current, query_timeout_milliseconds: Some(milliseconds))
}

/// Runs a pending migration that is older than the newest applied one. Its
/// history row records that it ran out of order.
///
/// ### Settings for the rare cases <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/emergency_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, accept_changed_files, allow_locked_down, allow_missing_down,
///   allow_out_of_order, settings,
/// }
///
/// /// The settings of a hotfix that reaches production before older
/// /// migrations: it runs out of order, and every use is recorded.
/// pub fn hotfix_settings() -> Settings {
///   settings()
///   |> allow_out_of_order
/// }
///
/// /// The settings to revert a migration on a locked database after its file
/// /// changed.
/// pub fn revert_settings() -> Settings {
///   settings()
///   |> allow_locked_down
///   |> accept_changed_files
/// }
///
/// /// The settings of an app whose migrations need no down section.
/// pub fn forward_only_settings() -> Settings {
///   settings()
///   |> allow_missing_down
/// }
/// ```
pub fn allow_out_of_order(current: Settings) -> Settings {
  Settings(..current, allow_out_of_order: True)
}

/// Lets down revert a migration whose file changed after it was applied.
/// Applying and validating always refuse a changed file.
///
/// ### Settings for the rare cases <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/emergency_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, accept_changed_files, allow_locked_down, allow_missing_down,
///   allow_out_of_order, settings,
/// }
///
/// /// The settings of a hotfix that reaches production before older
/// /// migrations: it runs out of order, and every use is recorded.
/// pub fn hotfix_settings() -> Settings {
///   settings()
///   |> allow_out_of_order
/// }
///
/// /// The settings to revert a migration on a locked database after its file
/// /// changed.
/// pub fn revert_settings() -> Settings {
///   settings()
///   |> allow_locked_down
///   |> accept_changed_files
/// }
///
/// /// The settings of an app whose migrations need no down section.
/// pub fn forward_only_settings() -> Settings {
///   settings()
///   |> allow_missing_down
/// }
/// ```
pub fn accept_changed_files(current: Settings) -> Settings {
  Settings(..current, accept_changed_files: True)
}

/// Lets down run while down is locked. Down stays locked after it.
///
/// ### Settings for the rare cases <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/emergency_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, accept_changed_files, allow_locked_down, allow_missing_down,
///   allow_out_of_order, settings,
/// }
///
/// /// The settings of a hotfix that reaches production before older
/// /// migrations: it runs out of order, and every use is recorded.
/// pub fn hotfix_settings() -> Settings {
///   settings()
///   |> allow_out_of_order
/// }
///
/// /// The settings to revert a migration on a locked database after its file
/// /// changed.
/// pub fn revert_settings() -> Settings {
///   settings()
///   |> allow_locked_down
///   |> accept_changed_files
/// }
///
/// /// The settings of an app whose migrations need no down section.
/// pub fn forward_only_settings() -> Settings {
///   settings()
///   |> allow_missing_down
/// }
/// ```
pub fn allow_locked_down(current: Settings) -> Settings {
  Settings(..current, allow_locked_down: True)
}

/// Locks down at the start of a run of up, before any migration, for a
/// production database.
///
/// ### Settings for a production deploy <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/production_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{type Settings, lock_down, settings}
///
/// /// The settings of a production deploy: each run locks down before
/// /// it applies any migration.
/// pub fn production_settings() -> Settings {
///   settings()
///   |> lock_down
/// }
/// ```
pub fn lock_down(current: Settings) -> Settings {
  Settings(..current, lock_down: True)
}

/// Reads a migration file that has no down section. Such a migration
/// cannot be reverted.
///
/// ### Settings for the rare cases <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/emergency_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{
///   type Settings, accept_changed_files, allow_locked_down, allow_missing_down,
///   allow_out_of_order, settings,
/// }
///
/// /// The settings of a hotfix that reaches production before older
/// /// migrations: it runs out of order, and every use is recorded.
/// pub fn hotfix_settings() -> Settings {
///   settings()
///   |> allow_out_of_order
/// }
///
/// /// The settings to revert a migration on a locked database after its file
/// /// changed.
/// pub fn revert_settings() -> Settings {
///   settings()
///   |> allow_locked_down
///   |> accept_changed_files
/// }
///
/// /// The settings of an app whose migrations need no down section.
/// pub fn forward_only_settings() -> Settings {
///   settings()
///   |> allow_missing_down
/// }
/// ```
pub fn allow_missing_down(current: Settings) -> Settings {
  Settings(..current, allow_missing_down: True)
}

/// Sets the command that runs the migrations of the app, for example
/// `gleam run -m proxy/migrate --`. The hints of the command line show it,
/// so that each hint is a command to copy.
///
/// ### Settings for the command line <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/command_settings.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/settings.{type Settings, command, settings}
///
/// /// The settings of an app whose migrations run with
/// /// `gleam run -m proxy/migrate --`, so that the hints of the command line
/// /// show that command.
/// pub fn command_settings() -> Settings {
///   settings()
///   |> command("gleam run -m proxy/migrate --")
/// }
/// ```
pub fn command(current: Settings, prefix: String) -> Settings {
  Settings(..current, command: Some(prefix))
}
