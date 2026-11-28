import dream_migrate/settings.{type Settings, lock_down, settings}

/// The settings of a production deploy: down is locked once the
/// migrations are applied.
pub fn production_settings() -> Settings {
  settings()
  |> lock_down
}
