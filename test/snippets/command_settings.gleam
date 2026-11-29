import dream_migrate/settings.{type Settings, command, settings}

/// The settings of an app whose migrations run with
/// `gleam run -m proxy/migrate --`, so that the hints of the command line
/// show that command.
pub fn command_settings() -> Settings {
  settings()
  |> command("gleam run -m proxy/migrate --")
}
