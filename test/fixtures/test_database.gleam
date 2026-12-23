//// A database of its own for one test, on the dream_postgres test server
//// at localhost:5436. It is made before the test and dropped after it.

import dream_postgres/config.{
  type Config, TimeoutAfter, TlsOff, database, default_config, host, password,
  port, set_pool_size, set_query_timeout, tls, user,
}
import dream_postgres/pool.{start_pool, stop_pool}
import dream_postgres/query.{run_sql}

/// Runs `next` with the config of a new, empty database, then drops it.
pub fn with_test_database(next: fn(Config) -> a) -> a {
  use name <- with_named_test_database()
  next(server_config(name))
}

/// Runs `next` with the name of a new, empty database, then drops it.
pub fn with_named_test_database(next: fn(String) -> a) -> a {
  let name = unique_database_name()
  let assert Ok(server) = start_pool(server_config("dream_test"))
  let assert Ok(Nil) = run_sql("CREATE DATABASE " <> name, server)
  let result = next(name)
  let assert Ok(Nil) =
    run_sql("DROP DATABASE " <> name <> " WITH (FORCE)", server)
  stop_pool(server)
  result
}

/// The config of a database on the test server.
pub fn server_config(name: String) -> Config {
  default_config()
  |> host("localhost")
  |> port(5436)
  |> user("dream")
  |> password("dream")
  |> database(name)
  |> set_pool_size(2)
  |> tls(TlsOff)
}

/// The config of a server that does not answer.
pub fn closed_port_config() -> Config {
  server_config("dream_test")
  |> port(1)
}

/// The config of the test server with the port 70000, which is out of
/// range, so the pool never starts.
pub fn out_of_range_port_config() -> Config {
  server_config("dream_test")
  |> port(70_000)
}

/// The config of the test server with a query timeout of 0 milliseconds,
/// which is below 1, so the pool never starts.
pub fn zero_query_timeout_config() -> Config {
  server_config("dream_test")
  |> set_query_timeout(TimeoutAfter(milliseconds: 0))
}

@external(erlang, "dream_migrate_fixture_ffi", "unique_database_name")
pub fn unique_database_name() -> String
