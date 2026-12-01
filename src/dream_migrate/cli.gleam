//// The command line of Dream Migrate. `run_command_line` reads the
//// arguments of the program, runs the command, prints what it gives, and
//// ends the program with its exit code: 0 on success, 1 on any refusal or
//// failure.
////
//// ### The main of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/app_main.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
////
//// ```gleam
//// import dream_migrate/cli.{run_command_line}
//// import dream_migrate/postgres.{postgres}
//// import dream_migrate/settings.{settings}
//// import dream_postgres/config.{default_config}
////
//// /// The main of the migration module of an app, which runs as
//// /// `gleam run -m app/migrate -- migrate`.
//// pub fn main() -> Nil {
////   run_command_line(settings(), postgres(default_config()))
//// }
//// ```

import dream_migrate/database.{type Database}
import dream_migrate/internal/cli/invocation.{run_arguments}
import dream_migrate/settings.{type Settings}
import gleam/io.{println, println_error}
import gleam/list.{each}

/// Runs the command that the arguments of the program name, on
/// `database` with `settings`. It prints the result to stdout, or an
/// error to stderr. Then it ends the program with exit code 0 on success
/// and 1 on any refusal or failure. It does not return.
///
/// ### The main of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/app_main.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/cli.{run_command_line}
/// import dream_migrate/postgres.{postgres}
/// import dream_migrate/settings.{settings}
/// import dream_postgres/config.{default_config}
///
/// /// The main of the migration module of an app, which runs as
/// /// `gleam run -m app/migrate -- migrate`.
/// pub fn main() -> Nil {
///   run_command_line(settings(), postgres(default_config()))
/// }
/// ```
pub fn run_command_line(
  settings: Settings,
  database: Database(connection),
) -> Nil {
  let finished = run_arguments(program_arguments(), settings, database)
  each(finished.stdout, println)
  each(finished.stderr, println_error)
  halt(finished.exit_code)
}

@external(erlang, "dream_migrate_cli_ffi", "program_arguments")
fn program_arguments() -> List(String)

@external(erlang, "erlang", "halt")
fn halt(exit_code: Int) -> Nil
