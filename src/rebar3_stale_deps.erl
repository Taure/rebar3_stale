-module(rebar3_stale_deps).
-moduledoc """
Works out which source files a change reaches.

Dependencies are read from the source text, not from compiled beams, and
are deliberately wide. A file depends on:

- every project module it calls or takes a `fun m:f/a` of
- every project module whose name appears in it as any other atom, such as
  a module passed around as a value, unless that name is also a project
  application
- every project header it includes, matched by file name
- for a file under `test` that names a project application and calls a
  function with `start` in its name, every source file of that
  application, so a suite that boots the application is affected by any
  change to it

A file that cannot be tokenised depends on everything.
""".

-export([scan/1, affected/3, tests/2]).

-export_type([scan/0, app/0]).

-type scan() ::
    all
    | #{calls := [atom()], names := [atom()], includes := [string()], starts := boolean()}.
-type app() :: {Name :: atom(), Dir :: file:filename()}.
-type index() :: #{
    modules := #{atom() => [file:filename()]},
    names := #{string() => [file:filename()]},
    sources := #{atom() => [file:filename()]},
    apps := [app()]
}.

-spec scan(binary()) -> scan().
scan(Source) ->
    case erl_scan:string(text(Source)) of
        {ok, Tokens, _} ->
            refs(Tokens, #{calls => [], names => [], includes => [], starts => false});
        {error, _, _} ->
            all
    end.

-doc """
The files reached from `Changed`, the changed files included.

`Scans` holds every file that exists now. A deleted file is in `Changed`
only, and still reaches the files that name it.
""".
-spec affected([file:filename()], #{file:filename() => scan()}, [app()]) -> [file:filename()].
affected(Changed, Scans, Apps) ->
    Paths = lists:usort(Changed ++ maps:keys(Scans)),
    Index = index(Paths, Apps),
    Edges = [
        {Dep, File}
     || {File, Scan} <- maps:to_list(Scans), Dep <- deps(File, Scan, Index, Paths), Dep =/= File
    ],
    lists:sort(sets:to_list(reach(Changed, group(Edges), sets:new([{version, 2}])))).

-doc """
The tests among `Paths`: module names for EUnit, suite paths without the
extension for Common Test.
""".
-spec tests(eunit | ct, [file:filename()]) -> [string()].
tests(Kind, Paths) ->
    lists:usort([
        target(Kind, Path)
     || Path <- Paths,
        filename:extension(Path) =:= ".erl",
        is_test(Kind, filename:basename(Path, ".erl"))
    ]).

text(Source) ->
    case unicode:characters_to_list(Source) of
        Text when is_list(Text) -> Text;
        _ -> binary_to_list(Source)
    end.

refs([{'-', _}, {atom, _, Include}, {'(', _}, {string, _, Path} | Rest], Scan) when
    Include =:= include; Include =:= include_lib
->
    #{includes := Includes} = Scan,
    refs(Rest, Scan#{includes := [filename:basename(Path) | Includes]});
refs([{atom, _, Module}, {':', _} | Rest], #{calls := Calls} = Scan) ->
    refs(Rest, Scan#{calls := [Module | Calls]});
refs([{atom, _, Name} | [{'(', _} | _] = Rest], #{names := Names, starts := Starts} = Scan) ->
    Start = string:find(atom_to_list(Name), "start") =/= nomatch,
    refs(Rest, Scan#{names := [Name | Names], starts := Starts orelse Start});
refs([{atom, _, Name} | Rest], #{names := Names} = Scan) ->
    refs(Rest, Scan#{names := [Name | Names]});
refs([_ | Rest], Scan) ->
    refs(Rest, Scan);
refs([], #{calls := Calls, names := Names, includes := Includes} = Scan) ->
    Scan#{
        calls := lists:usort(Calls),
        names := lists:usort(Names),
        includes := lists:usort(Includes)
    }.

-spec index([file:filename()], [app()]) -> index().
index(Paths, Apps) ->
    #{
        modules => group([
            {list_to_atom(filename:basename(Path, ".erl")), Path}
         || Path <- Paths, filename:extension(Path) =:= ".erl"
        ]),
        names => group([{filename:basename(Path), Path} || Path <- Paths]),
        sources => group([{App, Path} || Path <- Paths, {App, src} <- [place(Path, Apps)]]),
        apps => Apps
    }.

deps(_File, all, _Index, Paths) ->
    Paths;
deps(File, #{calls := Calls, names := Names, includes := Includes, starts := Starts}, Index, _) ->
    #{modules := Modules, names := Files, sources := Sources, apps := Apps} = Index,
    Booted =
        case place(File, Apps) of
            {_, test} when Starts -> [Path || App <- Names, Path <- maps:get(App, Sources, [])];
            _ -> []
        end,
    Named = [Name || Name <- Names, not lists:keymember(Name, 1, Apps)],
    [Path || Module <- Calls ++ Named, Path <- maps:get(Module, Modules, [])] ++
        [Path || Name <- Includes, Path <- maps:get(Name, Files, [])] ++
        Booted.

place(Path, Apps) ->
    Parts = filename:split(Path),
    Homes = [
        {length(Dir), Name, lists:nthtail(length(Dir), Parts)}
     || {Name, AppDir} <- Apps, Dir <- [filename:split(AppDir)], lists:prefix(Dir, Parts)
    ],
    case lists:reverse(lists:sort(Homes)) of
        [{_, Name, ["test" | _]} | _] -> {Name, test};
        [{_, Name, _} | _] -> {Name, src};
        [] -> none
    end.

group(Pairs) ->
    maps:groups_from_list(fun({Key, _}) -> Key end, fun({_, Value}) -> Value end, Pairs).

reach([], _Graph, Seen) ->
    Seen;
reach([File | Rest], Graph, Seen) ->
    case sets:is_element(File, Seen) of
        true -> reach(Rest, Graph, Seen);
        false -> reach(maps:get(File, Graph, []) ++ Rest, Graph, sets:add_element(File, Seen))
    end.

target(eunit, Path) -> filename:basename(Path, ".erl");
target(ct, Path) -> filename:rootname(Path).

is_test(eunit, Name) -> lists:suffix("_tests", Name) orelse lists:suffix("_test", Name);
is_test(ct, Name) -> lists:suffix("_SUITE", Name).
