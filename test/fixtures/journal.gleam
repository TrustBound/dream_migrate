//// Test database that records what the public migration API asks of a
//// database driver. The call is synchronous, so reads never need to wait.

import dream_migrate/database.{
  type AppliedMigration, type Database, type HistoryRow, type NewRun,
  type RunEnd, type Step, Database, LockRow,
}
import dream_migrate/error.{type Transaction, InTransaction, NoTransaction}
import fixtures/fake_database.{fake_database}
import fixtures/plan_inputs.{day_one}
import gleam/erlang/process.{type Subject, new_subject, receive, send}
import gleam/list.{reverse}

pub type Journal {
  Journal(
    database: Database(Nil),
    starts: Subject(NewRun),
    ends: Subject(RunEnd),
    statements: Subject(#(Transaction, Step)),
  )
}

pub fn record_runs(
  applied: List(AppliedMigration),
  history: List(HistoryRow),
) -> Journal {
  let starts = new_subject()
  let ends = new_subject()
  let statements = new_subject()
  let database =
    Database(
      ..fake_database(applied, history),
      with_locked_connection: fn(_, next) { Ok(next(Nil)) },
      upgrade_tables: fn(_) { Ok(Nil) },
      read_applied: fn(_) { Ok(applied) },
      read_history: fn(_) { Ok(history) },
      start_run: fn(run, _) { record(starts, run, 1) },
      finish_run: fn(end, _) { record(ends, end, Nil) },
      write_lock_row: fn(_, _, _) { Ok(LockRow("migrator", day_one())) },
      run_in_transaction: fn(step, _) {
        record(statements, #(InTransaction, step), Nil)
      },
      run_without_transaction: fn(step, _) {
        record(statements, #(NoTransaction, step), Nil)
      },
    )
  Journal(database:, starts:, ends:, statements:)
}

pub fn read_events(subject: Subject(event)) -> List(event) {
  collect(subject, [])
}

fn record(subject: Subject(event), event: event, reply: a) -> Result(a, b) {
  send(subject, event)
  Ok(reply)
}

fn collect(subject: Subject(event), events: List(event)) -> List(event) {
  case receive(subject, 0) {
    Ok(event) -> collect(subject, [event, ..events])
    Error(Nil) -> reverse(events)
  }
}
