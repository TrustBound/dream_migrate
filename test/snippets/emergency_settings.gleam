import dream_migrate/settings.{
  type Settings, set_changed_files_accepted, set_locked_down_allowed,
  set_missing_down_allowed, set_out_of_order_allowed, settings,
}

/// The settings of a hotfix that reaches production before older
/// migrations: it runs out of order, and every use is recorded.
pub fn hotfix_settings() -> Settings {
  settings()
  |> set_out_of_order_allowed
}

/// The settings to revert a migration on a locked database after its file
/// changed.
pub fn revert_settings() -> Settings {
  settings()
  |> set_locked_down_allowed
  |> set_changed_files_accepted
}

/// The settings of an app whose migrations need no down section.
pub fn forward_only_settings() -> Settings {
  settings()
  |> set_missing_down_allowed
}
