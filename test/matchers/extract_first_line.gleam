import dream_migrate/internal/cli/results.{type Printed}
import dream_test/types.{
  type MatchResult, AssertionFailure, MatchFailed, MatchOk,
}
import gleam/option.{None}

/// The first stdout line of a command, for a line that holds a time.
pub fn extract_first_line(result: MatchResult(Printed)) -> MatchResult(String) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(printed) -> first_line(printed.lines)
  }
}

fn first_line(lines: List(String)) -> MatchResult(String) {
  case lines {
    [line, ..] -> MatchOk(line)
    [] ->
      MatchFailed(AssertionFailure(
        operator: "extract_first_line",
        message: "Expected the command to print a line",
        payload: None,
      ))
  }
}
