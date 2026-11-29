//// PostgreSQL for Dream Migrate: the database functions that the core
//// runs, on one held connection with the migration lock.
////
//// ### The database of an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/app_database.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
////
//// ```gleam
//// import dream_migrate/database.{type Database}
//// import dream_migrate/postgres.{postgres}
//// import dream_postgres/config.{
////   NoTimeout, database, default_config, host, password, port, query_timeout, user,
//// }
//// import dream_postgres/pool.{type Connection}
////
//// /// The database that the migrations of an app run on, as the role that
//// /// owns its schema.
//// pub fn app_database(migrator_password: String) -> Database(Connection) {
////   default_config()
////   |> host("db.internal")
////   |> port(5432)
////   |> database("app")
////   |> user("migrator")
////   |> password(migrator_password)
////   |> query_timeout(NoTimeout)
////   |> postgres
//// }
//// ```

import gleam/result.{map_error, try}

import dream_migrate/database.{
  type CheckedFacts, type CheckedFailure, type Database, AppliedReadFailed,
  CheckedFacts, Database, HistoryReadFailed,
}
import dream_migrate/internal/postgres/applied.{read_applied}
import dream_migrate/internal/postgres/history.{
  finish_run, read_history, start_run, write_lock_row,
}
import dream_migrate/internal/postgres/lock.{with_locked_connection}
import dream_migrate/internal/postgres/steps.{
  run_in_transaction, run_without_transaction,
}
import dream_migrate/internal/postgres/tables.{upgrade_tables}
import dream_postgres/config.{type Config}
import dream_postgres/pool.{type Connection}

/// The PostgreSQL database of `config`. Each run opens one connection of
/// its own, and closes it at the end. The connection uses the query
/// timeout of `config`. Most migrations want `NoTimeout`, because
/// dream_postgres stops a query after 5 seconds by default.
///
/// ### The database of an app <a href="https://github.com/TrustBound/dream_migrate/blob/0.1.0/test/snippets/app_database.gleam"><img align="right" alt="Tested snippet" src="https://img.shields.io/badge/%F0%9F%A7%AA_tested-snippet-lightgreen.svg?style=flat-square"></a>
///
/// ```gleam
/// import dream_migrate/database.{type Database}
/// import dream_migrate/postgres.{postgres}
/// import dream_postgres/config.{
///   NoTimeout, database, default_config, host, password, port, query_timeout, user,
/// }
/// import dream_postgres/pool.{type Connection}
///
/// /// The database that the migrations of an app run on, as the role that
/// /// owns its schema.
/// pub fn app_database(migrator_password: String) -> Database(Connection) {
///   default_config()
///   |> host("db.internal")
///   |> port(5432)
///   |> database("app")
///   |> user("migrator")
///   |> password(migrator_password)
///   |> query_timeout(NoTimeout)
///   |> postgres
/// }
/// ```
pub fn postgres(config: Config) -> Database(Connection) {
  Database(
    with_locked_connection: fn(settings, next) {
      with_locked_connection(config, settings, next)
    },
    read_checked: fn(settings) {
      with_locked_connection(config, settings, read_checked_facts)
    },
    upgrade_tables:,
    read_applied:,
    read_history:,
    start_run:,
    write_lock_row:,
    finish_run:,
    run_in_transaction:,
    run_without_transaction:,
  )
}

fn read_checked_facts(
  connection: Connection,
) -> Result(CheckedFacts, CheckedFailure) {
  use applied <- try(read_applied(connection) |> map_error(AppliedReadFailed))
  use history <- try(read_history(connection) |> map_error(HistoryReadFailed))
  Ok(CheckedFacts(applied:, history:))
}
