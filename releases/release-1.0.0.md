# Dream Migrate 1.0.0 Release Notes

**Release Date:** Unreleased

This is the first release of Dream Migrate. It applies the SQL migration files of a Gleam app to PostgreSQL, one run at a time, and records every run in an append-only history. A migration that fails is never recorded as applied, and a run that stops halfway is closed by the next one.

## Key Highlights

- **One run at a time**: every run takes one PostgreSQL advisory lock, with the lock timeout and the statement timeout of your settings
- **A transaction for each migration**, or none for a file marked `--- migration:up:disable_transaction`, with a hint to split a file of two statements
- **Checks before every run**: the sha256 of each applied file, the order of pending files, and a block by a migration that may be half applied
- **An append-only history**, with repair for a failed migration, and the next run closing the row of a killed one
- **Down and the down lock**: revert the newest migration, plus lock down on production with the `lock-down` command
- **Repeatable files** for reference data, run when they are new or changed
- **A command line in one function**: `run_command_line`, with eight commands, exit codes and hints to copy
- **The upgrade from cigogne**: its `_migrations` table is kept and upgraded in one transaction

## What's New

### The migration module of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/app_migrate.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```gleam
import dream_migrate/cli.{run_command_line}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{command, settings}
import dream_postgres/config.{
  NoTimeout, database, default_config, set_query_timeout, user,
}

/// The migration module of an app, `src/app/migrate.gleam`. Run it with
/// `gleam run -m app/migrate -- migrate`.
pub fn main() -> Nil {
  let app_database =
    default_config()
    |> database("app")
    |> user("migrator")
    |> set_query_timeout(NoTimeout)
    |> postgres
  run_command_line(
    settings() |> command("gleam run -m app/migrate --"),
    app_database,
  )
}
```

The commands: `migrate`, `status` (`--json`), `validate`, `down`, `lock-down`, `unlock-down`, `repair` and `create`. Each prints its result to stdout, or any error to stderr. It ends with exit code 0 on success and 1 on any refusal or failure.

### A migration file <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/fixtures/runs/crash/20260101090000-create_widgets.sql"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```sql
--- migration:up
CREATE TABLE widgets (id bigint, color text);
--- migration:down
DROP TABLE widgets;
--- migration:end
```

A file named `{timestamp}-{name}.sql` has an up section, a down section, and an end line. A file whose up line is `--- migration:up:disable_transaction` runs outside a transaction, for statements such as `CREATE INDEX CONCURRENTLY`. A file in the `repeatable` folder, named `{number}_{name}.sql`, runs after the migrations whenever it is new or changed.

### The library

- `dream_migrate/migration`: `apply_migrations`, `run_revert`, `run_repair`, `set_down_lock`, `remove_down_lock`, `validate_migrations` and `create_migration`
- `dream_migrate/status`: `get_status`, with the state of each migration or repeatable file, the failed migration that blocks runs, and the down lock
- `dream_migrate/settings`: `settings()` and its setters, from `folder` to `command`
- `dream_migrate/postgres`: `postgres(config)`, the database of a Dream Postgres config
- `dream_migrate/error`: every failure as a `dream_errors.Error(MigrateError)`, with `get_migration_path`, `get_line_number`, `get_database_failure` and `split_hint`

## Testing

- On a Mac13,1, all 471 tests passed against PostgreSQL 16. The run covered all 1,111 executable source lines with Gleam 1.19.2.
- The tests run the command line in a new BEAM, so the exit codes and the lines that end the program count toward the coverage
- The tests prove lock contention, a killed run, a file outside a transaction and the split hint against the real server
- The tests also run each code block of the README, the guide and the doc comments

## Upgrading

1.0.0 is the first release of Dream Migrate, so no earlier version needs an upgrade. An app that kept its migrations with cigogne keeps its `_migrations` table: the first run upgrades it in one transaction (see "The upgrade from cigogne" in the README). Add Dream Migrate to your project:

```sh
gleam add dream_migrate
```

### Migration Guide

This is the first Hex release. Applications using the pre-release Git revision must update imports and calls. The command-line flags, migration file format and history schema are unchanged.

| Previous function | Current function |
| --- | --- |
| `revert_migration` | `run_revert` |
| `repair_migration` | `run_repair` |
| `lock_down` | `set_down_lock` |
| `unlock_down` | `remove_down_lock` |
| `statement_timeout_milliseconds` | `set_statement_timeout_milliseconds` |
| `lock_timeout_milliseconds` | `set_lock_timeout_milliseconds` |
| `allow_locked_down` | `set_locked_down_allowed` |
| `accept_changed_files` | `set_changed_files_accepted` |
| `allow_missing_down` | `set_missing_down_allowed` |
| `allow_out_of_order` | `set_out_of_order_allowed` |

For example, change `settings() |> allow_out_of_order()` to `settings() |> set_out_of_order_allowed()`. Use `run_revert(database, settings())` for a rollback. Inspect the returned Dream Errors 2 value before retrying a failure. Preserve its migration cause and any PostgreSQL details.

When you supply your own `Database`, move the connection argument to the end of these five callbacks.

| Callback | Previous arguments | Current arguments |
| --- | --- | --- |
| `start_run` | `connection, run` | `run, connection` |
| `write_lock_row` | `connection, action, reason` | `action, reason, connection` |
| `finish_run` | `connection, end` | `end, connection` |
| `run_in_transaction` | `connection, step` | `step, connection` |
| `run_without_transaction` | `connection, step` | `step, connection` |

## Documentation

- [dream_migrate](https://hexdocs.pm/dream_migrate) - v1.0.0
- [README](https://github.com/TrustBound/dream_migrate/blob/main/README.md)
- [Running migrations](https://github.com/TrustBound/dream_migrate/blob/main/docs/guides/running-migrations.md)
- [Using Dream Migrate with an app in another language](https://github.com/TrustBound/dream_migrate/blob/main/docs/guides/apps-in-other-languages.md)
- [Changelog](https://github.com/TrustBound/dream_migrate/blob/main/CHANGELOG.md)

## Community

- [Discussions](https://github.com/TrustBound/dream/discussions)
- [Report Issues](https://github.com/TrustBound/dream_migrate/issues)
- [Contributing Guide](https://github.com/TrustBound/dream_migrate/blob/main/CONTRIBUTING.md)
