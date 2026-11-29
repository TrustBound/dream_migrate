-module(dream_migrate_cli_ffi).
-export([program_arguments/0]).

%% The arguments of the program after its name, as UTF-8 binaries.
program_arguments() ->
    [unicode:characters_to_binary(Argument) || Argument <- init:get_plain_arguments()].
