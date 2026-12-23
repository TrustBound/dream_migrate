import dream_migrate/database.{type Database}
import dream_migrate/postgres.{postgres}
import dream_postgres/config.{
  NoTimeout, database, default_config, host, password, port, set_query_timeout,
  user,
}
import dream_postgres/pool.{type Connection}

/// The database that the migrations of an app run on, as the role that
/// owns its schema.
pub fn app_database(migrator_password: String) -> Database(Connection) {
  default_config()
  |> host("db.internal")
  |> port(5432)
  |> database("app")
  |> user("migrator")
  |> password(migrator_password)
  |> set_query_timeout(NoTimeout)
  |> postgres
}
