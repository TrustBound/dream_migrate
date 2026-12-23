import dream_migrate/cli.{run_command_line}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{command, settings}
import dream_postgres/config.{
  NoTimeout, database, default_config, set_query_timeout, user,
}

/// The migration module of an app, `src/app/migrate.gleam`. Run it with
/// `gleam run -m app/migrate -- migrate`.
pub fn main() -> Nil {
  let app_database =
    default_config()
    |> database("app")
    |> user("migrator")
    |> set_query_timeout(NoTimeout)
    |> postgres
  run_command_line(
    settings() |> command("gleam run -m app/migrate --"),
    app_database,
  )
}
