import dream_migrate/cli.{run_command_line}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{settings}
import dream_postgres/config.{default_config}

/// The main of the migration module of an app, which runs as
/// `gleam run -m app/migrate -- migrate`.
pub fn main() -> Nil {
  run_command_line(settings(), postgres(default_config()))
}
