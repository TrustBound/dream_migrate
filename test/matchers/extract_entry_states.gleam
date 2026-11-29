import dream_migrate/status.{type Entry, type State, type Status}
import dream_test/types.{type MatchResult, MatchFailed, MatchOk}
import gleam/list.{map}

/// The name and the state of each entry of a status, in order, for a
/// check that does not depend on when anything was applied.
pub fn extract_entry_states(
  result: MatchResult(Status),
) -> MatchResult(List(#(String, State))) {
  case result {
    MatchFailed(failure) -> MatchFailed(failure)
    MatchOk(status) -> MatchOk(map(status.migrations, name_and_state))
  }
}

fn name_and_state(entry: Entry) -> #(String, State) {
  #(entry.name, entry.state)
}
