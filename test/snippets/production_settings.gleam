import dream_migrate/settings.{type Settings, lock_down, settings}

/// The settings of a production deploy: each run locks down before
/// it applies any migration.
pub fn production_settings() -> Settings {
  settings()
  |> lock_down
}
