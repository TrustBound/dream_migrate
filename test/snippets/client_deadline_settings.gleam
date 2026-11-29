import dream_migrate/settings.{
  type Settings, query_timeout_milliseconds, settings,
}

/// The settings of an app whose database client gives up on a query after
/// 20 minutes.
pub fn client_deadline_settings() -> Settings {
  settings()
  |> query_timeout_milliseconds(1_200_000)
}
