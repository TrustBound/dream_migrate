//// The test run. It measures the line coverage of `src` and fails below
//// 100%.

import dream_migrate/check_test
import dream_migrate/cli_test
import dream_migrate/down_lock_test
import dream_migrate/error_test
import dream_migrate/internal/cli/arguments_test
import dream_migrate/internal/cli/invocation_test
import dream_migrate/internal/cli/messages_test
import dream_migrate/internal/cli/results_test
import dream_migrate/internal/cli/status_text_test
import dream_migrate/internal/migration/create_test
import dream_migrate/internal/migration/file_test
import dream_migrate/internal/migration/folder_test
import dream_migrate/internal/migration/plan_test
import dream_migrate/internal/migration/repair_test
import dream_migrate/internal/migration/settle_test
import dream_migrate/internal/migration/validate_test
import dream_migrate/internal/postgres/history_table_test
import dream_migrate/internal/postgres/lock_test
import dream_migrate/internal/postgres/reads_test
import dream_migrate/internal/postgres/steps_test
import dream_migrate/internal/postgres/tables_test
import dream_migrate/internal/postgres/writes_test
import dream_migrate/internal/status/json_test
import dream_migrate/migration_test
import dream_migrate/revert_test
import dream_migrate/settings_test
import dream_migrate/snippets_test
import dream_migrate/status_test
import dream_test/coverage.{
  type CoverageConfig, json_path, minimum_percent, show_missing,
}
import dream_test/reporters/bdd
import dream_test/reporters/progress
import dream_test/runner.{
  exit_on_failure, progress_reporter, results_reporters, run,
}

pub fn main() -> Nil {
  runner.new([
    file_test.tests(),
    folder_test.tests(),
    error_test.tests(),
    settings_test.tests(),
    lock_test.tests(),
    tables_test.tests(),
    history_table_test.tests(),
    reads_test.tests(),
    writes_test.tests(),
    steps_test.tests(),
    migration_test.tests(),
    revert_test.tests(),
    down_lock_test.tests(),
    check_test.tests(),
    plan_test.tests(),
    repair_test.tests(),
    settle_test.tests(),
    validate_test.tests(),
    create_test.tests(),
    status_test.tests(),
    json_test.tests(),
    arguments_test.tests(),
    messages_test.tests(),
    status_text_test.tests(),
    results_test.tests(),
    invocation_test.tests(),
    cli_test.tests(),
    snippets_test.tests(),
  ])
  |> progress_reporter(progress.new())
  |> results_reporters([bdd.new()])
  |> runner.coverage(coverage_config())
  |> exit_on_failure()
  |> run()
  Nil
}

fn coverage_config() -> CoverageConfig {
  coverage.new()
  |> show_missing()
  |> json_path("build/coverage/coverage.json")
  |> minimum_percent(100.0)
}
