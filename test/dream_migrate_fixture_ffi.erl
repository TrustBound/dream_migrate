-module(dream_migrate_fixture_ffi).
-export([read_sql_files/1, read_text_file/1]).

%% The name and the text of each .sql file in a folder, in name order.
read_sql_files(Folder) ->
    Names = lists:sort(filelib:wildcard("*.sql", binary_to_list(Folder))),
    [{unicode:characters_to_binary(Name),
      read_text_file(filename:join(Folder, Name))} || Name <- Names].

%% The text of a file.
read_text_file(Path) ->
    {ok, Text} = file:read_file(Path),
    Text.
