//// Runs of the command line in a new BEAM, which `dream_test/vm` starts,
//// so a test sees what the program prints and its exit code.

import dream_migrate/cli.{run_command_line}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{folder, settings}
import dream_test/vm.{type VmOutcome, arguments, format_error}
import fixtures/test_database.{server_config}
import gleam/result.{map_error}
import snippets/app_main

/// The database and the migration folder of a run of the command line.
/// It holds only data, so it can go to the new BEAM.
pub type CommandLineRun {
  CommandLineRun(database_name: String, folder: String)
}

/// Runs in the new BEAM: the command line on the test database of
/// `command_line_run`, with its migration folder.
pub fn command_line_main(command_line_run: CommandLineRun) -> Nil {
  run_command_line(
    settings() |> folder(command_line_run.folder),
    postgres(server_config(command_line_run.database_name)),
  )
}

/// Runs in the new BEAM: the main of the app snippet.
pub fn run_app_main(_input: Nil) -> Nil {
  app_main.main()
}

/// Runs the command line with `command` in a new BEAM.
pub fn run_in_new_beam(
  command: List(String),
  command_line_run: CommandLineRun,
) -> Result(VmOutcome, String) {
  vm.new()
  |> arguments(command)
  |> vm.run(main: command_line_main, input: command_line_run)
  |> map_error(format_error)
}

/// Runs the main of the app snippet with `command` in a new BEAM.
pub fn run_app_main_in_new_beam(
  command: List(String),
) -> Result(VmOutcome, String) {
  vm.new()
  |> arguments(command)
  |> vm.run(main: run_app_main, input: Nil)
  |> map_error(format_error)
}
