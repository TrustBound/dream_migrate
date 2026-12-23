//// What reached the database, in execution order. A repeatable has no
//// bookkeeping row, so use its public history name and file digest.

import dream_errors.{type Error}
import dream_migrate/database.{
  type AppliedMigration, type HistoryRow, type NewRun, type RunEnd,
}
import dream_migrate/error.{type MigrateError}
import dream_migrate/migration.{apply_migrations}
import dream_migrate/settings.{type Settings, folder, settings}
import dream_migrate/status.{Locked, get_status}
import fixtures/fake_database.{fake_database}
import fixtures/journal.{read_events, record_runs}
import gleam/list.{filter, map}
import gleam/option.{Some}
import gleam/result.{try}
import gleam/string.{starts_with}

pub type Started {
  Started(
    pending: List(String),
    out_of_order: List(String),
    repeatables: List(#(String, String)),
    settled: List(Int),
  )
}

pub fn read_starts(
  applied: List(AppliedMigration),
  history: List(HistoryRow),
  options: Settings,
) -> Result(Started, Error(MigrateError)) {
  let journal = record_runs(applied, history)
  use _ <- try(apply_migrations(journal.database, options))
  let starts = read_events(journal.starts)
  let ends = read_events(journal.ends)
  Ok(Started(
    pending: map(filter(starts, is_versioned), get_name),
    out_of_order: map(filter(starts, is_late), get_name),
    repeatables: map(filter(starts, is_repeatable), get_repeatable),
    settled: map(filter(ends, is_settled), get_id),
  ))
}

pub fn is_locked(history: List(HistoryRow)) -> Bool {
  let assert Ok(status) =
    get_status(
      fake_database([], history),
      settings() |> folder("test/fixtures/folders/empty"),
    )
  case status.down {
    Locked(..) -> True
    _ -> False
  }
}

fn is_late(start: NewRun) -> Bool {
  start.out_of_order
}

fn is_settled(end: RunEnd) -> Bool {
  end.settled_by_next_run
}

fn get_id(end: RunEnd) -> Int {
  end.id
}

fn is_versioned(start: NewRun) -> Bool {
  !is_repeatable(start)
}

fn is_repeatable(start: NewRun) -> Bool {
  starts_with(get_name(start), "repeatable/")
}

fn get_name(start: NewRun) -> String {
  let assert Some(name) = start.migration
  name
}

fn get_repeatable(start: NewRun) -> #(String, String) {
  let assert Some(hash) = start.sha256
  #(get_name(start), hash)
}
