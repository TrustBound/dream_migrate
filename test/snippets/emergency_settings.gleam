import dream_migrate/settings.{
  type Settings, accept_changed_files, allow_locked_down, allow_missing_down,
  allow_out_of_order, settings,
}

/// The settings of a hotfix that reaches production before older
/// migrations: it runs out of order, and every use is recorded.
pub fn hotfix_settings() -> Settings {
  settings()
  |> allow_out_of_order
}

/// The settings to revert a migration on a locked database after its file
/// changed.
pub fn revert_settings() -> Settings {
  settings()
  |> allow_locked_down
  |> accept_changed_files
}

/// The settings of an app whose migrations need no down section.
pub fn forward_only_settings() -> Settings {
  settings()
  |> allow_missing_down
}
