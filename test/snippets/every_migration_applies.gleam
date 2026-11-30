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
