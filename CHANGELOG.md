# Changelog

All notable changes to `dream_migrate` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - Unreleased

### Changed

- Pin Dream Postgres 3 and the development checker to full commits on the release branch. CI checks both sources against the lock and uses the pull request destination to enforce Hex on main.
- Run the release checks on main in a separate verification job. The publishing job checks the tag and commit again and records the checksum returned by Hex.
- Run CI for pull requests to every branch.
- Require `gleam_crypto` and `gleam_time` from 1.6.0, `gleam_json` from 3.0.2 and the development dependency `gleam_erlang` from 1.1.0. [Rangefinder](COMPATIBILITY.md) verified the eleven Hex minimums together with the existing Postgres revision.
- Renamed migration operations and settings setters, and moved the connection to the end of five database callbacks. See the [pre-release migration guide](releases/release-1.0.0.md#migration-guide).

### Added
- `dream_migrate/database`: the `Database(connection)` record that a
  database module fills, with its row and step types.
- `dream_migrate/report`: `Report`, `Ran`, `Action` and `Outcome`, what a
  run did.
- The plan of up: pending migrations in order, out-of-order refusal unless
  allowed, a refusal for a changed applied file, a block by a failed
  migration until it is repaired, a refusal for an applied migration whose
  file is missing, the running rows of a crashed run, and
  new or changed repeatable files. The down lock follows the latest lock or
  unlock row.
- Errors with no file: `DatabaseStepFailed` for each step of a run, and
  `MigrationNotRecorded` for SQL that was applied but not recorded.
- A config that is not valid, such as a port out of range or a query
  timeout below 1, is `ConfigInvalid` at the step `StartingPool`. Its
  kind is `Invalid`, with the message "could not start the database
  pool". A server that cannot be reached stays `Unavailable`.
- `dream_migrate/error`: every failure is a `dream_errors.Error(MigrateError)`, the error type of Dream Errors 2.0.0.
  `MigrateError` keeps the path of the file or folder and the exact
  reason. `Reason` groups the reasons by family: `FileFault`,
  `FolderFault`, `PlanFault` and `DatabaseFault`. `get_migration_path` and
  `get_line_number` read them.
- `MigrationFailed` with `DatabaseFailure`: what the database said about a
  migration that it refused. `get_database_failure` reads it, and `split_hint`
  tells to split a no-transaction file that fails with SQLSTATE 25001.
- Reading a migration folder: migration files in timestamp order, the
  `repeatable` folder in number order, and the lowercase sha256 of each
  file. A broken file is refused with its path and line.
- `dream_migrate/settings`: `settings()` with its pipe setters `folder`,
  `lock_timeout_milliseconds`, `statement_timeout_milliseconds`,
  `allow_out_of_order`, `accept_changed_files`, `allow_locked_down` and
  `allow_missing_down`.
- `lock_down` in `dream_migrate/migration`, and the `lock-down` command:
  one lock row with an optional reason. Down is locked only by it, and a
  database that is locked already gets no second row.
