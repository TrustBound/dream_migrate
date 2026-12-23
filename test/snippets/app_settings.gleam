import dream_migrate/settings.{
  type Settings, folder, set_lock_timeout_milliseconds,
  set_statement_timeout_milliseconds, settings,
}

/// The settings of an app that keeps its migrations in `db/migrations`,
/// waits 10 seconds at most for a lock, and stops a statement after 15
/// minutes.
pub fn app_settings() -> Settings {
  settings()
  |> folder("db/migrations")
  |> set_lock_timeout_milliseconds(10_000)
  |> set_statement_timeout_milliseconds(900_000)
}
