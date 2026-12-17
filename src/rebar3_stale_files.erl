-module(rebar3_stale_files).
-moduledoc false.

-export([project/1, paths/1, scans/2]).

-export_type([project/0]).

-type project() :: #{root := file:filename(), apps := [rebar3_stale_deps:app()]}.

-spec project(rebar_state:t()) -> project().
project(State) ->
    Root = filename:join(parts(rebar_dir:root_dir(State))),
    #{
        root => Root,
        apps => [
            {
                binary_to_atom(rebar_app_info:name(App)),
                relative(unicode:characters_to_list(rebar_app_info:dir(App)), Root)
            }
         || App <- apps(State)
        ]
    }.

-spec paths(project()) -> [file:filename()].
paths(#{root := Root, apps := Apps}) ->
    lists:usort([
        relative(File, Root)
     || {_, Dir} <- Apps,
        Sub <- ["src", "include", "test"],
        File <- filelib:wildcard(filename:join([Root, Dir, Sub, "**", "*.{erl,hrl}"]))
    ]).

-spec scans(file:filename(), [file:filename()]) -> #{file:filename() => rebar3_stale_deps:scan()}.
scans(Root, Paths) ->
    maps:from_list([{Path, scan(filename:join(Root, Path))} || Path <- Paths]).

apps(State) ->
    case rebar_state:current_app(State) of
        undefined -> rebar_state:project_apps(State);
        App -> [App]
    end.

scan(File) ->
    {ok, Source} = file:read_file(File),
    rebar3_stale_deps:scan(Source).

relative(Path, Root) ->
    RootParts = parts(Root),
    PathParts = parts(Path),
    case lists:prefix(RootParts, PathParts) of
        true -> join(lists:nthtail(length(RootParts), PathParts));
        false -> Path
    end.

parts(Path) ->
    [Part || Part <- filename:split(Path), Part =/= "."].

join([]) -> "";
join(Parts) -> filename:join(Parts).
