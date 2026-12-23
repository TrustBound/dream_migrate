# Running migrations

Your app's schema changes with its code. Every database it runs on has to follow: your laptop, CI, staging and production. Each change has to run once, in order, on each of them, and when one fails you need to know exactly what it left behind. Dream Migrate runs plain SQL files against PostgreSQL, one run at a time. It records every run, so you can see what happened and what to do next. This guide walks you through it from a first migration to tested code.

## Table of Contents

- [What you'll build](#what-youll-build)
- [Before you start](#before-you-start)
- [Step 1: Add a migration module to your app](#step-1-add-a-migration-module-to-your-app)
- [Step 2: Write your first migration](#step-2-write-your-first-migration)
- [Step 3: Apply the migrations](#step-3-apply-the-migrations)
- [Step 4: Check the database before you deploy](#step-4-check-the-database-before-you-deploy)
- [Step 5: Build an index outside a transaction](#step-5-build-an-index-outside-a-transaction)
- [Step 6: Keep reference data in a repeatable file](#step-6-keep-reference-data-in-a-repeatable-file)
- [Changing data: three rules](#changing-data-three-rules)
- [When a migration fails](#when-a-migration-fails)
- [Reverting, and the down lock](#reverting-and-the-down-lock)
- [Moving from cigogne](#moving-from-cigogne)
- [Test your migrations](#test-your-migrations)
- [Common pitfalls](#common-pitfalls)
- [Where to go next](#where-to-go-next)

## What you'll build

In this guide you'll:

- Add a migration module to your app, so that `gleam run -m app/migrate -- <command>` runs every command.
- Write a migration, apply it, and read the status of the database.
- Check a database before a deploy, with a command that changes nothing.
- Build an index with `CREATE INDEX CONCURRENTLY`, which PostgreSQL runs only outside a transaction.
- Keep the reference data that your code needs in a file that runs again each time it changes.
- Find a failed migration, fix it, and record the fix.
- Revert a migration, and lock down reverts on production.
- Test that every migration of your app applies.

## Before you start

You need Dream Migrate, and Dream Postgres for the connection:

```sh
gleam add dream_migrate dream_postgres
```

You also need PostgreSQL 16 or newer, and a role that owns the schema of your app. Dream Migrate runs on Erlang only.

## Step 1: Add a migration module to your app

The command line is one function, `run_command_line`. Give it the settings and the database. Call it from a `main` of its own:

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

`run_command_line` reads the arguments after `--`, runs the command, then prints the result to stdout, or any error to stderr. It ends the program with exit code 0 on success and 1 on any refusal or failure. It does not return. Run it with no command, and it lists the eight commands: `migrate`, `status`, `validate`, `down`, `lock-down`, `unlock-down`, `repair` and `create`.

Add the host, the password and the rest of your connection to the config, as for any Dream Postgres pool. Two lines of the module matter for migrations:

- `query_timeout(NoTimeout)`. Dream Postgres stops a query after 5 seconds by default, and a migration that builds an index or changes a large table can take longer. With `NoTimeout`, the client waits as long as the server runs the query.
- `command("gleam run -m app/migrate --")`. The hints of the command line put this in front of the command to run next, so each hint is a line that you can copy.

The other settings start from `settings()`: the folder `priv/migrations`, a lock timeout of 60 seconds, no statement timeout, and every on/off setting off. Change them with the setters in a pipe, for example `set_lock_timeout_milliseconds(10_000)` or `set_statement_timeout_milliseconds(900_000)`. Dream Migrate sets both timeouts on its connection before it takes the migration lock.

## Step 2: Write your first migration

Make the folder, then let the command line name the file:

- `mkdir -p priv/migrations`
- `gleam run -m app/migrate -- create create_widgets`

`create` writes `priv/migrations/{timestamp}-create_widgets.sql`, where the timestamp is the current UTC time as `YYYYMMDDHHMMSS`. It prints `created` and the path. The name is lowercase letters, digits and underscores. The new file has an up section and a down section, each with a comment to replace with SQL. `create` never overwrites a file.

Fill in the SQL:

### A migration file <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/fixtures/runs/crash/20260101090000-create_widgets.sql"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```sql
--- migration:up
CREATE TABLE widgets (id bigint, color text);
--- migration:down
DROP TABLE widgets;
--- migration:end
```

A migration file has three marker lines:

- `--- migration:up`, then the SQL that applies the migration.
- `--- migration:down`, then the SQL that reverts it.
- `--- migration:end`, which closes the file. Only blank lines may follow it.

Every migration file needs a down section. If your app never reverts, turn on `set_missing_down_allowed`, and such a migration cannot be reverted.

## Step 3: Apply the migrations

Run `gleam run -m app/migrate -- migrate`. With the file of Step 2 and the index of Step 5, it prints:

### What migrate prints <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/outputs/guide_migrate.txt"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```text
applied 20260101090000-create_widgets
applied 20260102090000-index_widgets
applied: 2, pending: 0
```

Here's what the run did:

1. It took one connection, then set the lock timeout and the statement timeout. Next it took the migration lock, a PostgreSQL advisory lock that every run of Dream Migrate takes. A second run waits for it as long as the lock timeout allows, then stops with an error that says another run may be applying migrations.
2. It made its two tables on the first run: `_migrations`, one row for each applied migration with the sha256 of its file, and `_migration_history`, one row for each action.
3. It applied each pending migration in timestamp order, each in its own transaction, and recorded it in the same transaction. A migration that fails leaves nothing behind, and is not recorded as applied.
4. It closed each history row with its outcome, and unlocked.

Run it again, and it prints `nothing to apply:` with the counts.

## Step 4: Check the database before you deploy

Two commands read the database and change nothing:

- `status` prints the counts, what needs attention, and the down lock. `status --json` prints the same status as one line of JSON, for a script or a dashboard.
- `validate` finds every problem at once: an applied file that changed, an applied migration whose file is missing, and a pending migration older than the newest applied one. With no problem, it prints `valid:` and the counts. With any problem, it prints them and exits with code 1, so a CI step fails.

After Step 3, `status` prints:

### What status prints <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/outputs/guide_status.txt"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```text
applied: 2, pending: 0, changed: 0, missing: 0, failed: 0
down: unlocked
```

Neither command upgrades the tables, so both are safe on a database that another tool migrated. Run `validate` in CI against a copy of production before each deploy.

`migrate` makes the same checks, and refuses to run when one fails. It compares the sha256 of each applied file with the one it recorded, so an edit to an applied migration is never ignored. To change an applied migration, write a new one. To run a migration that is older than the newest applied one, use `migrate --allow-out-of-order`, and its history row records that it ran out of order.

## Step 5: Build an index outside a transaction

PostgreSQL refuses to run some statements inside a transaction, such as `CREATE INDEX CONCURRENTLY`. Mark the file with the up line `--- migration:up:disable_transaction`:

### A migration that runs outside a transaction <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/fixtures/runs/crash/20260102090000-index_widgets.sql"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```sql
--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY IF NOT EXISTS widgets_id_index ON widgets (id);
--- migration:down
DROP INDEX CONCURRENTLY IF EXISTS widgets_id_index;
--- migration:end
```

Dream Migrate runs the SQL of this file as it is, then records it. Its down section runs outside a transaction too.

Keep one statement in each such file. PostgreSQL runs two statements of one message as one transaction, so this file fails:

### Two statements outside a transaction <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/fixtures/runs/two_indexes/20260102090000-index_widgets.sql"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```sql
--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY widgets_id_index ON widgets (id);
CREATE INDEX CONCURRENTLY widgets_color_index ON widgets (color);
--- migration:down
DROP INDEX widgets_id_index;
DROP INDEX widgets_color_index;
--- migration:end
```

`migrate` says why, and what to do:

### What migrate prints for two statements <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/outputs/guide_split_hint.txt"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```text
error: priv/migrations/20260102090000-index_widgets.sql: the database refused the migration: failed: CREATE INDEX CONCURRENTLY cannot run inside a transaction block (25001)
hint: This file runs outside a transaction and holds more than one statement. Put each statement in its own file.
```

The run is recorded as rolled back, nothing of it is applied, and it blocks nothing. Put each statement in its own file, and the next run applies both.

A file outside a transaction can fail halfway, after part of its SQL ran. Write each one so that it is safe to run again, as `IF NOT EXISTS` does above.

## Step 6: Keep reference data in a repeatable file

Some rows must exist for your code to work: a list of kinds, roles or plans. Keep them in a repeatable file, in the folder `repeatable` inside the migration folder, named `{number}_{name}.sql`:

### A repeatable file <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/fixtures/runs/repeatable_v1/repeatable/1_widget_kinds.sql"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```sql
--- migration:up
INSERT INTO widget_kinds (id, name) VALUES ('gear', 'Gear')
ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name;
--- migration:end
```

A repeatable file runs after the pending migrations, when it is new or when it changed since it last ran, in number order, and always in its own transaction. `migrate` prints `ran repeatable/1_widget_kinds` for it. It has no down section, and it is never reverted.

Because it runs again each time it changes, a repeatable file must give the same result each time. Write it as an upsert, with `INSERT ... ON CONFLICT ... DO UPDATE`, and never with a `DELETE` or an `UPDATE` of other rows.

## Changing data: three rules

A migration changes the schema. Data needs more care, because it is different on each database, and a slow statement holds its locks for as long as it runs. Follow these three rules:

1. **Reference data that the code needs goes in an upsert-only repeatable file**, as in [Step 6](#step-6-keep-reference-data-in-a-repeatable-file). Every database gets the same rows, and a change to them is a change to one file.
2. **A one-off fix is a small, fast normal migration.** For example, one `UPDATE` that sets a default on the rows that have none. It runs in the transaction of its migration, so it is applied whole or not at all.
3. **A large backfill is never a migration.** A migration holds its locks until it ends, and a backfill of millions of rows can run for hours. Run it as a job of its own, in batches that can stop and start again, after the migration that adds its columns.

## When a migration fails

When a migration inside a transaction fails, PostgreSQL rolls it back. Nothing of it is applied, `migrate` prints what the database said, and the next run tries it again.

When a migration outside a transaction fails, part of its SQL may be applied. Dream Migrate records the run as failed, and refuses every later run until you look at it:

### What migrate prints while a failed migration blocks runs <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/outputs/guide_blocked.txt"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```text
error: blocked by a failed migration: 20260102090000-index_widget_parts (history row 2) ran outside a transaction and may be half applied. Fix the database, then repair the migration
hint: gleam run -m app/migrate -- repair 20260102090000-index_widget_parts --reason "..."
```

Fix the database by hand, for example by dropping a half-built index. Then record the fix, with a reason:

- `gleam run -m app/migrate -- repair 20260102090000-index_widget_parts --reason "dropped the invalid index"`

`repair` writes a repair row that points at the failed run, then prints `repaired` with the migration. The next `migrate` tries the migration again.

When the process of a run is killed in the middle of a migration, its history row stays `running`. The next run closes it before it does anything else. It closes the row as applied when `_migrations` has the migration. It closes it as rolled back when the migration ran inside a transaction without being recorded, or as failed when it ran outside one, so that a person checks it.

The history is append-only. Each row is closed once, and never changed or deleted after that.

## Reverting, and the down lock

`down` reverts the newest applied migration: it runs the down section of its file, removes its row from `_migrations`, and records the run in the history. It prints `reverted` and the migration, or `nothing to revert`. It refuses while a failed migration is not repaired, when the file is missing or has no down section, and when the file changed after it was applied. `down --accept-changed-files` runs a changed file, and its history row says so.

A revert drops data. To keep it from running on production by mistake, lock down there:

- In your production deploy, run `lock-down --reason "production"` before `migrate`. It writes one lock row, then prints `down: locked` with who locked it, when, and the reason. On a database that is locked already, it writes nothing, and prints `down: already locked, nothing was written`.
- On a locked database, `down` refuses. It says who locked it, when and why, then tells you how to go on. `down --allow-locked-down` reverts anyway, and the database stays locked.
- `unlock-down --reason "restored copy for testing"` unlocks it, for example on a copy of production. The next `lock-down` locks it again.

## Moving from cigogne

Dream Migrate reads the `_migrations` table that cigogne makes, and the one that a deploy script made in the same shape. On its first `migrate`, it upgrades the database in one transaction:

- It keeps every row of `_migrations`, and writes the sha256 of each one in lowercase, as Dream Migrate compares them.
- It adds a unique key on the timestamp of `_migrations`, so a timestamp is applied once. When two rows share a timestamp, it changes nothing, and the error names them.
- It makes `_migration_history`.

Keep your migration files where they are, and point `folder` at them. Run `validate` first: it never upgrades the tables, so it shows every problem on the old database before you change anything.

## Test your migrations

Test your migrations on a real PostgreSQL, the version that production runs. This test applies every migration of a folder to an empty test database. It uses [Dream Test](https://hexdocs.pm/dream_test):

### A test that applies every migration <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/every_migration_applies.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```gleam
import dream_migrate/migration.{apply_migrations}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{folder, settings}
import dream_postgres/config.{type Config}
import dream_test/matchers.{be_ok, or_fail_with, should}
import dream_test/types.{type AssertionResult}

/// A test that applies every migration of the folder `migrations` to the
/// empty test database of `config`.
pub fn every_migration_applies(
  config: Config,
  migrations: String,
) -> Result(AssertionResult, String) {
  apply_migrations(postgres(config), settings() |> folder(migrations))
  |> should
  |> be_ok()
  |> or_fail_with("Expected every migration to apply")
}
```

Call it from an `it` with the config of a new, empty database, and drop the database after the test. Dream Migrate's own tests run each command this way against PostgreSQL 16.

To test the module of Step 1, which ends the program, run it in a new BEAM with `dream_test/vm`. It gives you the exit code, stdout and stderr. The lines that ran count toward your coverage. See [Test a program that ends the BEAM](https://github.com/TrustBound/dream_test/blob/main/docs/guides/testing-commands.md).

## Common pitfalls

**A migration stops after 5 seconds.** *Symptom:* a migration that builds an index fails with a timeout of the client. *Fix:* Dream Postgres stops a query after 5 seconds by default. Set `query_timeout(NoTimeout)` on the config of your migration module, as in [Step 1](#step-1-add-a-migration-module-to-your-app).

**An edit to an applied migration.** *Symptom:* `migrate` refuses a file that changed after it was applied. *Fix:* restore the file from git, and write a new migration for the change.

**Two statements outside a transaction.** *Symptom:* SQLSTATE 25001 and the hint to split the file. *Fix:* put each statement in its own file, as in [Step 5](#step-5-build-an-index-outside-a-transaction).

**A backfill in a migration.** *Symptom:* a deploy waits for hours, and the app waits on the locks of the migration. *Fix:* follow [rule 3](#changing-data-three-rules), and run the backfill as a job of its own.

**Hints without your command.** *Symptom:* a hint says `repair ...` with nothing in front of it. *Fix:* set `command` in the settings, as in [Step 1](#step-1-add-a-migration-module-to-your-app).

## Where to go next

- [API reference on HexDocs](https://hexdocs.pm/dream_migrate): every setting, `apply_migrations` with the other functions of `dream_migrate/migration`, `get_status`, and the errors.
- [Dream Postgres](https://hexdocs.pm/dream_postgres): the config of the connection.
- [Test a program that ends the BEAM](https://github.com/TrustBound/dream_test/blob/main/docs/guides/testing-commands.md): test your migration module in a new BEAM.
