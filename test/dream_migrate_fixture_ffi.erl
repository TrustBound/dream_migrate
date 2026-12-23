-module(dream_migrate_fixture_ffi).
-export([write_sql_file/2, read_sql_files/1, read_text_file/1, make_unreadable_file/1,
         make_empty_folder/1, unique_database_name/0]).

%% The name and the text of each .sql file in a folder, in name order.
read_sql_files(Folder) ->
    Names = lists:sort(filelib:wildcard("*.sql", binary_to_list(Folder))),
    [{unicode:characters_to_binary(Name),
      read_text_file(filename:join(Folder, Name))} || Name <- Names].

%% The text of a file.
read_text_file(Path) ->
    {ok, Text} = file:read_file(Path),
    Text.

%% Makes a migration file that cannot be read, in a folder of its own, and
%% gives the path of the folder. The file has no read permission.
make_unreadable_file(Folder) ->
    Path = filename:join(Folder, <<"20260101000000-create_notes.sql">>),
    ok = filelib:ensure_dir(Path),
    _ = file:delete(Path),
    ok = file:write_file(Path, <<"--- migration:up\nSELECT 1;\n">>),
    ok = file:change_mode(Path, 0),
    Folder.

%% Makes a folder with nothing in it, and gives its path. Whatever an
%% earlier run left in it is deleted.
make_empty_folder(Folder) ->
    _ = file:del_dir_r(Folder),
    ok = filelib:ensure_path(Folder),
    Folder.

%% A database name that no other test run uses.
unique_database_name() ->
    Number = erlang:unique_integer([positive]),
    Time = os:system_time(microsecond),
    iolist_to_binary(io_lib:format("dream_migrate_test_~b_~b", [Time, Number])).

%% Make the subdirectory for repeatable SQL when needed.
write_sql_file(Path, Text) ->
    ok = filelib:ensure_dir(Path),
    ok = file:write_file(Path, Text, [exclusive]),
    nil.
