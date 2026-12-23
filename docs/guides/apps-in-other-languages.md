# Using Dream Migrate with an app in another language

Your app is written in Rails, Go or Node. You want migrations that run one at a time, record every run, and never record a failed migration as applied. You don't have to move the app to Gleam for that. A small Gleam project next to the app holds the migrations. It runs them on your laptop and in your deploy. This guide sets up that project.

## Table of Contents

- [What you'll build](#what-youll-build)
- [Before you start](#before-you-start)
- [Step 1: Make the project](#step-1-make-the-project)
- [Step 2: Write the migration module](#step-2-write-the-migration-module)
- [Step 3: Run it on your laptop](#step-3-run-it-on-your-laptop)
- [Step 4: Run it in a deploy](#step-4-run-it-in-a-deploy)
- [Common pitfalls](#common-pitfalls)
- [Where to go next](#where-to-go-next)

## What you'll build

In this guide you'll:

- Add a Gleam project, `db/`, next to your app.
- Write its migration module, which reads the database from `DATABASE_URL`.
- Run the migrations on your laptop, and in a deploy image that has only Erlang.

The project sits next to your app:

- `your-app/`: your app, in any language.
- `db/gleam.toml`: the Gleam project.
- `db/src/migrate.gleam`: the migration module.
- `db/priv/migrations/`: the migration files.

## Before you start

You need Gleam with Erlang/OTP on your laptop, plus PostgreSQL 16 or newer.

The module reads one environment variable, `DATABASE_URL`, in the form that libpq reads: `postgresql://user:password@host:port/database?sslmode=verify-full`. With no `sslmode`, the connection uses TLS. It checks the certificate and the host, as `verify-full` does. On your laptop, a server with no TLS needs `?sslmode=disable`.

When `DATABASE_URL` is not set or is not a valid URL, the module prints the error to stderr and ends with exit code 1, so a deploy that runs it fails before it changes anything.

## Step 1: Make the project

Make the folder `db` next to your app, and give it this `gleam.toml`:

### db/gleam.toml <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/fixtures/apps_in_other_languages/gleam.toml"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```toml
name = "migrate"
version = "1.0.0"

[dependencies]
dream_config = ">= 2.0.0 and < 3.0.0"
dream_migrate = ">= 1.0.0 and < 2.0.0"
dream_postgres = ">= 3.0.0 and < 4.0.0"
gleam_stdlib = ">= 1.0.0 and < 2.0.0"
```

The project is named `migrate`, so `gleam run` runs `src/migrate.gleam`. Put your migration files in `db/priv/migrations/`. A migration file is plain SQL with marker lines:

### db/priv/migrations/20260101090000-create_users.sql <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/fixtures/apps_in_other_languages/priv/migrations/20260101090000-create_users.sql"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```sql
--- migration:up
CREATE TABLE users (id bigint PRIMARY KEY, email text NOT NULL);
--- migration:down
DROP TABLE users;
--- migration:end
```

The [running migrations guide](running-migrations.md#step-2-write-your-first-migration) explains each marker line, and how to name a file.

## Step 2: Write the migration module

### db/src/migrate.gleam <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/other_language_migrate.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>

```gleam
import dream_config/loader.{describe, get_required}
import dream_errors.{get_message}
import dream_migrate/cli.{run_command_line}
import dream_migrate/postgres.{postgres}
import dream_migrate/settings.{command, folder, settings}
import dream_postgres/config.{type Config, NoTimeout, set_query_timeout}
import dream_postgres/url.{parse_database_url}
import gleam/io.{println_error}
import gleam/result.{map, map_error, try}

/// The migration module of an app in another language,
/// `db/src/migrate.gleam`. Run it with `gleam run -- migrate`, with
/// `DATABASE_URL` set.
pub fn main() -> Nil {
  case database_config() {
    Ok(config) ->
      run_command_line(
        settings() |> folder("priv/migrations") |> command("migrate"),
        postgres(config),
      )
    Error(problem) -> fail(problem)
  }
}

/// The config of `DATABASE_URL`, with no query timeout, so a long
/// migration can finish.
fn database_config() -> Result(Config, String) {
  use database_url <- try(get_required("DATABASE_URL") |> map_error(describe))
  parse_database_url(database_url)
  |> map_error(get_message)
  |> map(set_query_timeout(_, NoTimeout))
}

fn fail(problem: String) -> Nil {
  println_error("error: " <> problem)
  halt(1)
}

@external(erlang, "erlang", "halt")
fn halt(exit_code: Int) -> Nil
```

Here's what it does:

1. `get_required` reads `DATABASE_URL`, and `parse_database_url` turns it into the config of the connection, with the TLS of its `sslmode`.
2. `query_timeout(NoTimeout)` lets a long migration finish. Dream Postgres stops a query after 5 seconds by default.
3. `run_command_line` runs the command of the arguments, with the migrations of `priv/migrations`, then prints the result. It ends the program with exit code 0 on success and 1 on any refusal or failure.
4. When the config cannot be read, `fail` prints `error:` with the reason to stderr. Then it ends the program with exit code 1.

`command("migrate")` is what the hints of the command line put in front of the command to run next. Set it to the way your team runs the module, such as `"cd db && gleam run --"`.

## Step 3: Run it on your laptop

From the folder of your app, run `cd db && gleam run -- migrate`, with `DATABASE_URL` set. The other commands run the same way: `gleam run -- status`, `gleam run -- validate`, and `gleam run -- create add_users_name` for a new migration file.

With `DATABASE_URL` not set, it prints:

`error: Required environment variable not set: DATABASE_URL`

## Step 4: Run it in a deploy

The deploy image doesn't need Gleam. Build the project as an Erlang shipment, and the image needs only Erlang:

1. In `db`, run `gleam export erlang-shipment`. It writes the shipment to `build/erlang-shipment`.
2. Copy that folder into the image.
3. Run `./entrypoint.sh run migrate` with `DATABASE_URL` set, as a step of the deploy before the new version of your app starts. The arguments after `run` go to the module.

The shipment carries `priv/migrations` at `migrate/priv/migrations`. The module reads the folder `priv/migrations` from the folder where the run starts, so start the run in the shipment's `migrate` folder, as `cd migrate && ../entrypoint.sh run migrate` does, or give `folder` the full path. `entrypoint.sh` does not change the folder itself.

The step ends with exit code 1 when a migration fails or a check refuses the run, so a deploy that stops on a failed step stops there, before the new version of your app starts.

## Common pitfalls

**The run finds no migrations.** *Symptom:* `status` counts no migration, or the folder cannot be read. *Fix:* start the run in the folder that holds `priv/migrations`, or give `folder` the full path.

**A server with no TLS.** *Symptom:* the connection fails on a laptop or in CI. *Fix:* with no `sslmode`, the connection requires TLS. Add `?sslmode=disable` for a local server only, and keep `verify-full` for production.

**No `DATABASE_URL` in the deploy step.** *Symptom:* the step prints `error: Required environment variable not set: DATABASE_URL` and ends with exit code 1. *Fix:* give the step the same secret that your app reads, as `DATABASE_URL`. A user, password or database name with characters such as `@` or `/` goes in percent-encoded, and `parse_database_url` decodes it.

## Where to go next

- [Running migrations](running-migrations.md): every command, files outside a transaction, repeatable files, repair, the down lock, and testing.
- [`dream_postgres/url`](https://hexdocs.pm/dream_postgres/dream_postgres/url.html): every part of `DATABASE_URL` that `parse_database_url` reads.
- [Dream Config](https://hexdocs.pm/dream_config): reading the environment, and `.env` files for development.
