//// Reads the arguments of the command line into one command, or the
//// reason that they are not one.

import gleam/bool.{guard}
import gleam/list.{contains, drop, filter_map, find, first, last, map}
import gleam/option.{type Option, from_result}
import gleam/result.{replace_error, try}
import gleam/string.{starts_with}

/// A command of the command line, with its flags.
pub type Command {
  MigrateCommand(allow_out_of_order: Bool)
  StatusCommand(json: Bool)
  ValidateCommand
  DownCommand(allow_locked_down: Bool, accept_changed_files: Bool)
  LockDownCommand(reason: Option(String))
  UnlockDownCommand(reason: Option(String))
  RepairCommand(migration: String, reason: Option(String))
  CreateCommand(name: String)
}

/// Why the arguments are not a command.
pub type ArgumentError {
  /// No command was given.
  NoCommand
  /// The first argument is not a command.
  UnknownCommand(command: String)
  /// The command does not take `word`. `takes` is what it takes.
  NotTaken(command: String, word: String, takes: List(String))
  /// repair was given no migration name.
  RepairWithoutName
  /// create was given no name.
  CreateWithoutName
  /// `--reason` was given no text.
  ReasonWithoutText
}

/// The commands, by their word.
type CommandName {
  Migrate
  Status
  Validate
  Down
  LockDown
  UnlockDown
  Repair
  Create
}

/// One argument after the command.
type Word {
  FlagWord(flag: String)
  ReasonWord(text: String)
  NameWord(name: String)
}

const reason_flag = "--reason"

/// The command of `arguments`, the arguments after the program name.
pub fn parse_arguments(
  arguments: List(String),
) -> Result(Command, ArgumentError) {
  case arguments {
    [] -> Error(NoCommand)
    [command, ..rest] -> parse_command(command, rest)
  }
}

fn parse_command(
  command: String,
  rest: List(String),
) -> Result(Command, ArgumentError) {
  use name <- try(get_command_name(command))
  use words <- try(parse_words(rest))
  use Nil <- try(validate_arguments(name, words))
  build_command(name, words)
}

fn get_command_name(command: String) -> Result(CommandName, ArgumentError) {
  case command {
    "migrate" -> Ok(Migrate)
    "status" -> Ok(Status)
    "validate" -> Ok(Validate)
    "down" -> Ok(Down)
    "lock-down" -> Ok(LockDown)
    "unlock-down" -> Ok(UnlockDown)
    "repair" -> Ok(Repair)
    "create" -> Ok(Create)
    _ -> Error(UnknownCommand(command))
  }
}

fn get_command_word(name: CommandName) -> String {
  case name {
    Migrate -> "migrate"
    Status -> "status"
    Validate -> "validate"
    Down -> "down"
    LockDown -> "lock-down"
    UnlockDown -> "unlock-down"
    Repair -> "repair"
    Create -> "create"
  }
}

/// The flags that a command takes.
fn get_command_flags(name: CommandName) -> List(String) {
  case name {
    Migrate -> ["--allow-out-of-order"]
    Status -> ["--json"]
    Down -> ["--allow-locked-down", "--accept-changed-files"]
    LockDown | UnlockDown | Repair -> [reason_flag]
    Validate | Create -> []
  }
}

/// Whether a command takes a name after it.
fn has_name_argument(name: CommandName) -> Bool {
  name == Repair || name == Create
}

fn parse_words(arguments: List(String)) -> Result(List(Word), ArgumentError) {
  case arguments {
    [] -> Ok([])
    [flag, text, ..rest] if flag == reason_flag -> parse_reason(text, rest)
    [flag] if flag == reason_flag -> Error(ReasonWithoutText)
    [word, ..rest] ->
      parse_words(rest) |> result.map(prepend(_, get_word(word)))
  }
}

fn parse_reason(
  text: String,
  rest: List(String),
) -> Result(List(Word), ArgumentError) {
  use <- guard(starts_with(text, "--"), Error(ReasonWithoutText))
  parse_words(rest) |> result.map(prepend(_, ReasonWord(text)))
}

fn prepend(words: List(Word), word: Word) -> List(Word) {
  [word, ..words]
}

fn get_word(argument: String) -> Word {
  case starts_with(argument, "--") {
    True -> FlagWord(argument)
    False -> NameWord(argument)
  }
}

/// Refuses the first flag that the command does not take, then the first
/// name that it does not take.
fn validate_arguments(
  name: CommandName,
  words: List(Word),
) -> Result(Nil, ArgumentError) {
  let flags = get_command_flags(name)
  let extra_names = drop(filter_map(words, format_name_text), count_names(name))
  case find(map(words, format_flag_text), is_not_taken(_, flags)), extra_names {
    Ok(flag), _ | Error(Nil), [flag, ..] ->
      Error(NotTaken(command: get_command_word(name), word: flag, takes: flags))
    Error(Nil), [] -> Ok(Nil)
  }
}

fn count_names(name: CommandName) -> Int {
  case has_name_argument(name) {
    True -> 1
    False -> 0
  }
}

/// The flag of a word: `--reason` for a reason, and `""` for a name.
fn format_flag_text(word: Word) -> String {
  case word {
    FlagWord(flag:) -> flag
    ReasonWord(..) -> reason_flag
    NameWord(..) -> ""
  }
}

fn is_not_taken(flag: String, flags: List(String)) -> Bool {
  flag != "" && !contains(flags, flag)
}

fn format_name_text(word: Word) -> Result(String, Nil) {
  case word {
    NameWord(name:) -> Ok(name)
    FlagWord(..) | ReasonWord(..) -> Error(Nil)
  }
}

fn format_reason_text(word: Word) -> Result(String, Nil) {
  case word {
    ReasonWord(text:) -> Ok(text)
    FlagWord(..) | NameWord(..) -> Error(Nil)
  }
}

fn build_command(
  name: CommandName,
  words: List(Word),
) -> Result(Command, ArgumentError) {
  case name {
    Migrate ->
      Ok(
        MigrateCommand(allow_out_of_order: has_flag(
          words,
          "--allow-out-of-order",
        )),
      )
    Status -> Ok(StatusCommand(json: has_flag(words, "--json")))
    Validate -> Ok(ValidateCommand)
    Down ->
      Ok(DownCommand(
        allow_locked_down: has_flag(words, "--allow-locked-down"),
        accept_changed_files: has_flag(words, "--accept-changed-files"),
      ))
    LockDown -> Ok(LockDownCommand(reason: get_reason(words)))
    UnlockDown -> Ok(UnlockDownCommand(reason: get_reason(words)))
    Repair ->
      get_name(words)
      |> replace_error(RepairWithoutName)
      |> result.map(repair_command(_, get_reason(words)))
    Create ->
      get_name(words)
      |> replace_error(CreateWithoutName)
      |> result.map(create_command)
  }
}

fn has_flag(words: List(Word), flag: String) -> Bool {
  contains(words, FlagWord(flag))
}

/// The text of the last `--reason`, if any.
fn get_reason(words: List(Word)) -> Option(String) {
  filter_map(words, format_reason_text) |> last |> from_result
}

fn get_name(words: List(Word)) -> Result(String, Nil) {
  first(filter_map(words, format_name_text))
}

fn repair_command(migration: String, reason: Option(String)) -> Command {
  RepairCommand(migration:, reason:)
}

fn create_command(name: String) -> Command {
  CreateCommand(name:)
}
