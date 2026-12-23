<div align="center">
  <img src="https://raw.githubusercontent.com/TrustBound/dream/main/ricky_and_lucy.png" alt="Ricky Moony and Lucy, a moon shaped mascot for Dream with the star shaped mascot for Gleam, each with cute cartoon eyes and a smile" width="200">

<b>Database migrations you can trust in production.</b>

</div>

<br />

<div align="center">
  <a href="https://hex.pm/packages/dream_migrate"><img src="https://img.shields.io/hexpm/v/dream_migrate" alt="Hex Package"></a>
  <a href="https://github.com/TrustBound/dream_migrate/releases"><img src="https://img.shields.io/github/v/release/TrustBound/dream_migrate?label=Release" alt="Latest Release"></a>
  <a href="https://hexdocs.pm/dream_migrate"><img src="https://img.shields.io/badge/hex-docs-lightgreen.svg" alt="HexDocs"></a>
  <a href="https://github.com/TrustBound/dream_migrate/actions/workflows/ci.yml?query=branch%3Amain"><img src="https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/TrustBound/dream_migrate/badges/coverage.json" alt="Coverage"></a>
  <a href="https://github.com/TrustBound/dream_migrate/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License"></a>
  <a href="https://gleam.run"><img src="https://img.shields.io/badge/gleam-%E2%9C%A8-ffaff3" alt="Gleam"></a>
</div>

<br />

## What is Dream Migrate?

Dream Migrate runs your SQL migrations with the care production needs. Each migration runs in its own transaction and is recorded in that same transaction, so a failed change is never marked as applied. Every run takes a lock, then checks the hash and order of every file before it touches anything. It adds who did what to a history that's never rewritten. When something does go wrong, the next run finds a crashed one and closes it. An error that has a fix ends with the exact command to run.

## Features

### Safe runs

One run at a time, and each migration whole or not at all. [Read more](docs/guides/running-migrations.md#step-3-apply-the-migrations)

| Feature | What you get |
| --- | --- |
| 🔒 **One run at a time** | Every run takes one PostgreSQL advisory lock, and a second run waits for it as long as the lock timeout allows (60 seconds by default) |
| 📦 **A transaction for each migration** | A migration and its record commit together, so a failed migration leaves nothing behind |
| 🧱 **Outside a transaction when PostgreSQL needs it** | `--- migration:up:disable_transaction` runs `CREATE INDEX CONCURRENTLY`, and a file with two statements gets a hint to split it |
| ⏱️ **Timeouts from your settings** | A lock timeout and a statement timeout, set on the connection before the run takes the lock |

### Checks

Every run checks the files against the database before it changes anything. [Read more](docs/guides/running-migrations.md#step-4-check-the-database-before-you-deploy)

| Feature | What you get |
| --- | --- |
| 🧮 **A sha256 for every file** | An edit to an applied migration is refused, never ignored |
| 🔢 **Order** | A pending migration older than the newest applied one is refused, unless you allow out of order, and its history row says so |
| 🛑 **Blocked by a failed run** | A migration that may be half applied blocks every later run until you repair it |
| ✅ **Validate** | Every changed file, missing file and out-of-order migration at once, with exit code 1 for CI. It changes nothing in the database |

### History and repair

Every action is a row, and every row is closed once. [Read more](docs/guides/running-migrations.md#when-a-migration-fails)

| Feature | What you get |
| --- | --- |
| 📜 **Append-only history** | One row for each up, down, repair, lock and unlock. Each row records who ran it and when, with the SQLSTATE of a failure |
| 🩹 **Repair** | `repair <migration> --reason "..."` records your fix by hand, and the next run tries the migration again |
| 🧹 **Crashed runs closed** | The next run closes the row that a killed run left running: as applied, rolled back, or failed for a person to check |

### Down and the down lock

Revert the newest migration, and keep reverts off production. [Read more](docs/guides/running-migrations.md#reverting-and-the-down-lock)

| Feature | What you get |
| --- | --- |
| ↩️ **Revert the newest** | `down` runs the down section of the newest applied migration, inside a transaction or outside one, as its up section ran |
| 🔐 **The down lock** | `lock-down --reason "..."` locks down on production, and `down` refuses there until `unlock-down` or `--allow-locked-down` |
| ✍️ **Changed files on down** | A changed file is refused, unless you accept it, and its history row says so |

### Repeatable files

Reference data that every database needs. [Read more](docs/guides/running-migrations.md#step-6-keep-reference-data-in-a-repeatable-file)

| Feature | What you get |
| --- | --- |
| 🔁 **Run when changed** | Files in `repeatable/` run after the migrations when they are new or changed, each in its own transaction |
| 🌱 **Never reverted** | No down section, so an upsert of your reference data is the whole file |

### Status and JSON

See where every database stands. [Read more](docs/guides/running-migrations.md#step-4-check-the-database-before-you-deploy)

| Feature | What you get |
| --- | --- |
| 📋 **Status** | The counts, what needs attention, the failed migration that blocks runs, and the down lock |
| 🧾 **JSON** | `status --json` prints the same status as one line of JSON, for scripts and dashboards |

### The command line

Eight commands in one module of your app. [Read more](docs/guides/running-migrations.md#step-1-add-a-migration-module-to-your-app)

| Feature | What you get |
| --- | --- |
| 🖥️ **Eight commands** | `migrate`, `status`, `validate`, `down`, `lock-down`, `unlock-down`, `repair` and `create` |
| 🚦 **Exit codes** | 0 on success, 1 on any refusal or failure |
| 💡 **Hints to copy** | When there is a command to run next, the hint gives it, with your app's command in front of it |

### The upgrade from cigogne

Keep the table and the files that you have. [Read more](docs/guides/running-migrations.md#moving-from-cigogne)

| Feature | What you get |
| --- | --- |
| 🐦 **Reads cigogne's table** | Every row of `_migrations` kept, with its sha256 in lowercase and a unique key on its timestamp |
| 🛡️ **Check first** | `validate` never upgrades the tables, so you see every problem before anything changes |

## A Quick Example

### The migration module of an app <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/test/snippets/app_migrate.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a> <a href="https://github.com/TrustBound/dream_migrate/blob/1.0.0/docs/guides/running-migrations.md#the-migration-module-of-an-app-"><img align="right" alt="Guide: Running migrations" title="Guide: Running migrations" src="https://img.shields.io/badge/%F0%9F%93%96_read-guide-blue.svg?style=flat-square"></a>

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

**Run this:** `gleam run -m app/migrate -- migrate` → each applied migration on its own line, then the counts.

## Installation

```sh
gleam add dream_migrate
```

## Guides

- [Running migrations](docs/guides/running-migrations.md): from a first migration to tested code: the migration module, files inside or outside a transaction, repeatable files, the three rules for data, repair, the down lock, and the move from cigogne.
- [Using Dream Migrate with an app in another language](docs/guides/apps-in-other-languages.md): a small Gleam project next to a Rails, Go or Node app that runs its migrations, on a laptop and in a deploy image that has only Erlang.

## Requirements

- Gleam 1.19.2 or newer.
- Erlang/OTP 28 or newer. Dream Migrate runs on Erlang only.
- PostgreSQL 16 or newer.

## About Dream

[Dream](https://github.com/TrustBound/dream) is a collection of Gleam packages for building production web applications. Each package implements its standards completely and is fully tested. All of them share one naming style. TrustBound builds Dream for its own production systems and shares it in the hope that it helps yours.

Dream Migrate works on its own. You don't need the rest of Dream to use it.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
