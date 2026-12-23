//// A run of the migrations in a new BEAM, which `dream_test/vm` ends in
//// the middle of a migration, as when the process of a run is killed.
////
//// What the tests prove: a run whose OS process ends in the middle of a
//// migration leaves its history row `running`, and the next run closes
//// it.
////
//// How the process ends: dream_test/vm ends the child BEAM at its timeout.
//// It asks the child to write its coverage report and call `erlang:halt`,
//// and uses `kill -9` only as a fallback. So the end is normally a halt,
//// not a SIGKILL.
////
//// Why a halt stands in for a crash: when the OS process ends, by halt or
//// by `kill -9`, its sockets close, and PostgreSQL sees the client gone in
//// the same way. No dream_migrate code runs after either one, so no
//// cleanup in dream_migrate can hide a bug.
////
//// Why the migration sets `client_connection_check_interval = '100ms'`:
//// so PostgreSQL notices the dropped client within 100 ms and releases
//// the session lock. Then the next run does not wait for the 30-second
//// sleep to end.
////
//// Why the migration runs outside a transaction: an in-transaction file
//// would be closed as rolled_back and run again on the next run, which
//// would sleep another 30 seconds.
////
//// What it does not cover: a machine or network failure that sends no
//// close at all. There, PostgreSQL finds out only through TCP keepalives.

import dream_migrate/migration.{apply_migrations}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{folder, settings}
import dream_test/vm.{type VmError, type VmOutcome, new, run, timeout_ms}
import fixtures/test_database.{server_config}

/// The folder whose one migration waits 30 seconds outside a transaction.
pub const waiting_folder = "test/fixtures/runs/killed"

/// Runs in the new BEAM: applies the migrations of `waiting_folder` to
/// the test database named `database_name`.
pub fn apply_waiting_migration(database_name: String) -> Nil {
  let _report =
    apply_migrations(
      postgres(server_config(database_name)),
      settings() |> folder(waiting_folder),
    )
  Nil
}

/// Applies the migrations of `waiting_folder` in a new BEAM, and ends that
/// BEAM after 2 seconds, while its migration still waits.
pub fn kill_run_during_migration(
  database_name: String,
) -> Result(VmOutcome, VmError) {
  new()
  |> timeout_ms(2000)
  |> run(main: apply_waiting_migration, input: database_name)
}
