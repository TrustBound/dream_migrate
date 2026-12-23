//// A migration command as a shell observes it. Only values cross the VM
//// boundary. Construct the connection pool inside the child process.

import dream_migrate/cli.{run_command_line}
import dream_migrate/database.{
  type AppliedMigration, type HistoryRow, type LockRow, Database, LockRow,
  SectionFailed,
}
import dream_migrate/error.{type DatabaseFailure}
import dream_migrate/postgres.{postgres}
import dream_migrate/report.{type Action, UnlockDown}
import dream_migrate/settings.{type Settings}
import dream_test/vm.{Halted, VmOutcome, arguments, new, run}
import fixtures/journal.{record_runs}
import fixtures/plan_inputs.{day_one, day_two}
import fixtures/test_database.{out_of_range_port_config, server_config}
import gleam/string.{drop_end, ends_with, split}

pub type Target {
  DatabaseName(String)
  InvalidPort
  Snapshot(List(AppliedMigration), List(HistoryRow))
  Refused(DatabaseFailure)
}

pub type Finished {
  Finished(stdout: List(String), stderr: List(String), exit_code: Int)
}

pub type Printed {
  Printed(lines: List(String), exit_code: Int)
}

pub fn execute(input: #(Settings, Target)) -> Nil {
  let #(settings, target) = input
  run_target(target, settings)
}

pub fn observe(
  arguments_list: List(String),
  settings: Settings,
  target: Target,
) -> Finished {
  let assert Ok(VmOutcome(ending: Halted, exit_code:, stdout:, stderr:)) =
    new()
    |> arguments(arguments_list)
    |> run(main: execute, input: #(settings, target))
  Finished(stdout: lines(stdout), stderr: lines(stderr), exit_code:)
}

pub fn run_cli(
  words: List(String),
  settings: Settings,
  target: Target,
) -> Result(Printed, Finished) {
  let observed = observe(words, settings, target)
  case observed.stderr {
    [] -> Ok(Printed(lines: observed.stdout, exit_code: observed.exit_code))
    _ -> Error(observed)
  }
}

fn lines(output: String) -> List(String) {
  case output {
    "" -> []
    _ -> {
      let assert True = ends_with(output, "\n")
      split(drop_end(output, 1), "\n")
    }
  }
}

fn get_author(action: Action) -> Result(LockRow, DatabaseFailure) {
  case action {
    UnlockDown -> Ok(LockRow("dara", day_two()))
    _ -> Ok(LockRow("migrator", day_one()))
  }
}

fn run_target(target: Target, settings: Settings) -> Nil {
  case target {
    DatabaseName(name) ->
      run_command_line(settings, postgres(server_config(name)))
    InvalidPort ->
      run_command_line(settings, postgres(out_of_range_port_config()))
    Snapshot(applied, history) -> run_snapshot(applied, history, settings)
    Refused(failure) -> run_refused(failure, settings)
  }
}

fn run_snapshot(
  applied: List(AppliedMigration),
  history: List(HistoryRow),
  settings: Settings,
) -> Nil {
  let base = record_runs(applied, history).database
  run_command_line(
    settings,
    Database(..base, write_lock_row: fn(action, _, _) { get_author(action) }),
  )
}

fn run_refused(failure: DatabaseFailure, settings: Settings) -> Nil {
  let base = record_runs([], []).database
  run_command_line(
    settings,
    Database(..base, run_without_transaction: fn(_, _) {
      Error(SectionFailed(failure))
    }),
  )
}
