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
  use name <- try(command_name(command))
  use words <- try(read_words(rest))
  use Nil <- try(refuse_not_taken(name, words))
  build_command(name, words)
}

fn command_name(command: String) -> Result(CommandName, ArgumentError) {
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

fn command_word(name: CommandName) -> String {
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
fn command_flags(name: CommandName) -> List(String) {
  case name {
    Migrate -> ["--allow-out-of-order"]
    Status -> ["--json"]
    Down -> ["--allow-locked-down", "--accept-changed-files"]
    LockDown | UnlockDown | Repair -> [reason_flag]
    Validate | Create -> []
  }
}

/// Whether a command takes a name after it.
fn takes_name(name: CommandName) -> Bool {
  name == Repair || name == Create
}

fn read_words(arguments: List(String)) -> Result(List(Word), ArgumentError) {
  case arguments {
    [] -> Ok([])
    [flag, text, ..rest] if flag == reason_flag -> read_reason(text, rest)
    [flag] if flag == reason_flag -> Error(ReasonWithoutText)
    [word, ..rest] -> read_words(rest) |> result.map(prepend(_, word_of(word)))
  }
}

fn read_reason(
  text: String,
  rest: List(String),
) -> Result(List(Word), ArgumentError) {
  use <- guard(starts_with(text, "--"), Error(ReasonWithoutText))
  read_words(rest) |> result.map(prepend(_, ReasonWord(text)))
}

fn prepend(words: List(Word), word: Word) -> List(Word) {
  [word, ..words]
}

fn word_of(argument: String) -> Word {
  case starts_with(argument, "--") {
    True -> FlagWord(argument)
    False -> NameWord(argument)
  }
}

/// Refuses the first flag that the command does not take, then the first
/// name that it does not take.
fn refuse_not_taken(
  name: CommandName,
  words: List(Word),
) -> Result(Nil, ArgumentError) {
  let flags = command_flags(name)
  let extra_names = drop(filter_map(words, name_text), name_count(name))
  case find(map(words, flag_text), is_not_taken(_, flags)), extra_names {
    Ok(flag), _ | Error(Nil), [flag, ..] ->
      Error(NotTaken(command: command_word(name), word: flag, takes: flags))
    Error(Nil), [] -> Ok(Nil)
  }
}

fn name_count(name: CommandName) -> Int {
  case takes_name(name) {
    True -> 1
    False -> 0
  }
}

/// The flag of a word: `--reason` for a reason, and `""` for a name.
fn flag_text(word: Word) -> String {
  case word {
    FlagWord(flag:) -> flag
    ReasonWord(..) -> reason_flag
    NameWord(..) -> ""
  }
}

fn is_not_taken(flag: String, flags: List(String)) -> Bool {
  flag != "" && !contains(flags, flag)
}

fn name_text(word: Word) -> Result(String, Nil) {
  case word {
    NameWord(name:) -> Ok(name)
    FlagWord(..) | ReasonWord(..) -> Error(Nil)
  }
}

fn reason_text(word: Word) -> Result(String, Nil) {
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
    LockDown -> Ok(LockDownCommand(reason: reason_of(words)))
    UnlockDown -> Ok(UnlockDownCommand(reason: reason_of(words)))
    Repair ->
      name_of(words)
      |> replace_error(RepairWithoutName)
      |> result.map(repair_command(_, reason_of(words)))
    Create ->
      name_of(words)
      |> replace_error(CreateWithoutName)
      |> result.map(create_command)
  }
}

fn has_flag(words: List(Word), flag: String) -> Bool {
  contains(words, FlagWord(flag))
}

/// The text of the last `--reason`, if any.
fn reason_of(words: List(Word)) -> Option(String) {
  filter_map(words, reason_text) |> last |> from_result
}

fn name_of(words: List(Word)) -> Result(String, Nil) {
  first(filter_map(words, name_text))
}

fn repair_command(migration: String, reason: Option(String)) -> Command {
  RepairCommand(migration:, reason:)
}

fn create_command(name: String) -> Command {
  CreateCommand(name:)
}
