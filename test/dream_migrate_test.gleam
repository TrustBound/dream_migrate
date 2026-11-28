//// The test run. It measures the line coverage of `src` and fails below
//// 100%.

import dream_test/coverage.{
  type CoverageConfig, json_path, minimum_percent, show_missing,
}
import dream_test/reporters/bdd
import dream_test/reporters/progress
import dream_test/runner.{
  allow_no_tests, exit_on_failure, progress_reporter, results_reporters, run,
}

pub fn main() -> Nil {
  runner.new([])
  |> progress_reporter(progress.new())
  |> results_reporters([bdd.new()])
  |> runner.coverage(coverage_config())
  // The package has no code yet, so the run has no tests yet.
  |> allow_no_tests()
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
