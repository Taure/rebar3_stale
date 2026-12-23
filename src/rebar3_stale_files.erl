-module(rebar3_stale_files).
-moduledoc false.

-include_lib("kernel/include/file.hrl").

-export([project/1, paths/1, scans/2, is_source/1]).

-export_type([project/0, rebar_state/0]).

%% rebar_state:t() is only defined inside a running rebar3.
-type rebar_state() :: term().
-type project() :: #{root := file:filename(), apps := [rebar3_stale_deps:app()]}.

-spec project(rebar_state()) -> project().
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
    Dirs = [join(parts(Dir) ++ [Sub]) || {_, Dir} <- Apps, Sub <- ["src", "include", "test"]],
    Configs = [join(parts(Dir) ++ ["rebar.config"]) || {_, Dir} <- Apps],
    lists:usort(
        [Path || Path <- ["rebar.config", "rebar.lock" | Configs], regular(Root, Path)] ++
            [Path || Dir <- ["test" | Dirs], Path <- walk(Root, Dir)]
    ).

-spec scans(file:filename(), [file:filename()]) -> #{file:filename() => rebar3_stale_deps:scan()}.
scans(Root, Paths) ->
    maps:from_list([
        {Path, scan(filename:join(Root, Path))}
     || Path <- Paths, is_source(Path)
    ]).

-spec is_source(file:filename()) -> boolean().
is_source(Path) ->
    lists:member(filename:extension(Path), [".erl", ".hrl"]).

apps(State) ->
    case rebar_state:current_app(State) of
        undefined -> rebar_state:project_apps(State);
        App -> [App]
    end.

%% Symlinked directories are not entered: a link to a parent never ends.
walk(Root, Dir) ->
    case file:list_dir(filename:join(Root, Dir)) of
        {ok, Names} -> lists:append([entry(Root, filename:join(Dir, Name)) || Name <- Names]);
        {error, _} -> []
    end.

entry(Root, Path) ->
    case file:read_link_info(filename:join(Root, Path)) of
        {ok, #file_info{type = directory}} ->
            case lists:suffix("_SUITE_data", Path) of
                true -> [];
                false -> walk(Root, Path)
            end;
        {ok, _} ->
            [Path || is_source(Path) orelse lists:suffix(".app.src", Path), regular(Root, Path)];
        {error, _} ->
            []
    end.

regular(Root, Path) ->
    filelib:is_regular(filename:join(Root, Path)).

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
