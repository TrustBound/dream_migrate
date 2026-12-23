import dream_config/loader.{describe, get_required}
import dream_errors.{get_message}
import dream_migrate/cli.{run_command_line}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{command, folder, settings}
import dream_postgres/config.{type Config, NoTimeout, set_query_timeout}
import dream_postgres/url.{parse_database_url}
import gleam/io.{println_error}
import gleam/result.{map, map_error, try}

/// The migration module of an app in another language,
/// `db/src/migrate.gleam`. Run it with `gleam run -- migrate`, with
/// `DATABASE_URL` set.
pub fn main() -> Nil {
  case database_config() {
    Ok(config) ->
      run_command_line(
        settings() |> folder("priv/migrations") |> command("migrate"),
        postgres(config),
      )
    Error(problem) -> fail(problem)
  }
}

/// The config of `DATABASE_URL`, with no query timeout, so a long
/// migration can finish.
fn database_config() -> Result(Config, String) {
  use database_url <- try(get_required("DATABASE_URL") |> map_error(describe))
  parse_database_url(database_url)
  |> map_error(get_message)
  |> map(set_query_timeout(_, NoTimeout))
}

fn fail(problem: String) -> Nil {
  println_error("error: " <> problem)
  halt(1)
}

@external(erlang, "erlang", "halt")
fn halt(exit_code: Int) -> Nil
