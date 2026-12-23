//// One run of the command line, from its arguments to what it prints and
//// its exit code. It prints nothing itself.

import dream_migrate/database.{type Database}
import dream_migrate/internal/cli/arguments.{type Command, parse_arguments}
import dream_migrate/internal/cli/messages.{
  format_argument_error_lines, format_error_lines,
}
import dream_migrate/internal/cli/results.{Printed, run_command}
import dream_migrate/settings.{type Settings}

/// What a run of the command line prints to stdout or to stderr, with its
/// exit code: 0 on success, 1 on any refusal or failure.
pub type Finished {
  Finished(stdout: List(String), stderr: List(String), exit_code: Int)
}

/// Reads `arguments`, the arguments after the program name, runs the
/// command and gives what to print.
pub fn run_arguments(
  arguments: List(String),
  settings: Settings,
  database: Database(connection),
) -> Finished {
  case parse_arguments(arguments) {
    Ok(command) -> run_parsed(command, settings, database)
    Error(error) ->
      Finished(
        stdout: [],
        stderr: format_argument_error_lines(error, settings.command),
        exit_code: 1,
      )
  }
}

fn run_parsed(
  command: Command,
  settings: Settings,
  database: Database(connection),
) -> Finished {
  case run_command(command, settings, database) {
    Ok(Printed(lines:, exit_code:)) ->
      Finished(stdout: lines, stderr: [], exit_code:)
    Error(error) ->
      Finished(
        stdout: [],
        stderr: format_error_lines(error, command, settings.command),
        exit_code: 1,
      )
  }
}
