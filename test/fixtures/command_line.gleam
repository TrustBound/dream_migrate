//// Runs of the command line in a new BEAM, which `dream_test/vm` starts,
//// so a test sees what the program prints and its exit code.

import dream_migrate/cli.{run_command_line}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{command, folder, settings}
import dream_test/vm.{
  type VmError, type VmOutcome, arguments, directory, environment, format_error,
}
import fixtures/test_database.{server_config}
import gleam/result.{map_error}
import snippets/app_main
import snippets/app_migrate
import snippets/other_language_migrate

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

/// Runs in the new BEAM: the command line as the guide sets it up, with
/// the command `gleam run -m app/migrate --` for the hints.
pub fn guide_command_line_main(command_line_run: CommandLineRun) -> Nil {
  run_command_line(
    settings()
      |> folder(command_line_run.folder)
      |> command("gleam run -m app/migrate --"),
    postgres(server_config(command_line_run.database_name)),
  )
}

/// Runs in the new BEAM: the main of the migration module snippet.
pub fn run_app_migrate(_input: Nil) -> Nil {
  app_migrate.main()
}

/// Runs the command line as the guide sets it up, with `command`, in a new
/// BEAM.
pub fn run_guide_in_new_beam(
  command: List(String),
  command_line_run: CommandLineRun,
) -> Result(VmOutcome, String) {
  vm.new()
  |> arguments(command)
  |> vm.run(main: guide_command_line_main, input: command_line_run)
  |> map_error(format_error)
}

/// Runs the main of the migration module snippet with `command` in a new
/// BEAM.
pub fn run_app_migrate_in_new_beam(
  command: List(String),
) -> Result(VmOutcome, String) {
  vm.new()
  |> arguments(command)
  |> vm.run(main: run_app_migrate, input: Nil)
  |> map_error(format_error)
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

/// The folder of the guide for an app in another language: its
/// `gleam.toml` and its `priv/migrations`.
pub const other_language_folder = "test/fixtures/apps_in_other_languages"

/// Runs in the new BEAM: the main of the module for an app in another
/// language.
pub fn run_other_language_migrate(_input: Nil) -> Nil {
  other_language_migrate.main()
}

/// Runs the module for an app in another language with `command` in a new
/// BEAM, in `other_language_folder`, with the environment `variables`.
pub fn run_other_language_in_new_beam(
  command: List(String),
  variables: List(#(String, String)),
) -> Result(VmOutcome, VmError) {
  vm.new()
  |> arguments(command)
  |> environment(variables)
  |> directory(other_language_folder)
  |> vm.run(main: run_other_language_migrate, input: Nil)
}

/// Runs the command line as the guide sets it up, with `command`, in a new
/// BEAM that starts in `project_folder` and reads its migrations from
/// `priv/migrations`, so the output names `priv/migrations/...`.
pub fn run_guide_in_project(
  command: List(String),
  database_name: String,
  project_folder: String,
) -> Result(VmOutcome, String) {
  vm.new()
  |> arguments(command)
  |> directory(project_folder)
  |> vm.run(
    main: guide_command_line_main,
    input: CommandLineRun(database_name:, folder: "priv/migrations"),
  )
  |> map_error(format_error)
}
