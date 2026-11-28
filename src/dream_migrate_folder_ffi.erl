-module(dream_migrate_folder_ffi).
-export([list_folder/1, read_file/1]).

%% The entries of a folder, each with whether it is a folder itself.
list_folder(Folder) ->
    case file:list_dir(Folder) of
        {ok, Names} -> {ok, [entry(Folder, Name) || Name <- Names]};
        {error, Reason} -> {error, atom_to_binary(Reason)}
    end.

entry(Folder, Name) ->
    Path = filename:join(Folder, Name),
    {unicode:characters_to_binary(Name), filelib:is_dir(Path)}.

%% The bytes of a file.
read_file(Path) ->
    case file:read_file(Path) of
        {ok, Bytes} -> {ok, Bytes};
        {error, Reason} -> {error, atom_to_binary(Reason)}
    end.
