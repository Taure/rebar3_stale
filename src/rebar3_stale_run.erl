-module(rebar3_stale_run).
-moduledoc false.

-export([do/2]).

-type kind() :: eunit | ct.
-type selection() :: all | unchanged | {tests, [string()]}.

-spec do(kind(), rebar3_stale_files:rebar_state()) ->
    {ok, rebar3_stale_files:rebar_state()} | {error, term()}.
do(Kind, State) ->
    {Args, _} = rebar_state:command_parsed_args(State),
    #{root := Root} = Project = rebar3_stale_files:project(State),
    Paths = rebar3_stale_files:paths(Project),
    Current = rebar3_stale_manifest:checksums(Root, Paths),
    BaseDir = rebar_dir:base_dir(State),
    Selection =
        case proplists:get_value(all, Args, false) of
            true -> all;
            false -> select(Kind, Project, Current, rebar3_stale_manifest:load(BaseDir, Kind))
        end,
    case run(Kind, Selection, State) of
        {ok, _} = Passed ->
            ok = rebar3_stale_manifest:save(BaseDir, Kind, Current),
            Passed;
        Failed ->
            Failed
    end.

-spec select(
    kind(),
    rebar3_stale_files:project(),
    rebar3_stale_manifest:checksums(),
    {ok, rebar3_stale_manifest:checksums()} | none
) -> selection().
select(Kind, _Project, _Current, none) ->
    rebar_api:info("stale: no manifest found, running all ~ts", [label(Kind)]),
    all;
select(Kind, #{root := Root, apps := Apps}, Current, {ok, Old}) ->
    Changed = rebar3_stale_manifest:changed(Old, Current),
    case {Changed, [Path || Path <- Changed, not rebar3_stale_files:is_source(Path)]} of
        {[], _} ->
            unchanged;
        {_, []} ->
            Scans = rebar3_stale_files:scans(Root, maps:keys(Current)),
            Affected = rebar3_stale_deps:affected(Changed, Scans, Apps),
            Tests = rebar3_stale_deps:tests(Kind, [P || P <- Affected, is_map_key(P, Current)]),
            %% rebar3 splits the names it is given on commas.
            case [Test || Test <- Tests, lists:member($,, Test)] of
                [] -> {tests, Tests};
                _ -> all
            end;
        {_, Config} ->
            rebar_api:info("stale: ~ts changed", [lists:join(", ", Config)]),
            all
    end.

run(Kind, all, State) ->
    rebar_api:info("stale: running all ~ts", [label(Kind)]),
    test(Kind, State);
run(Kind, unchanged, State) ->
    rebar_api:info("stale: no changes detected, skipping ~ts", [label(Kind)]),
    {ok, State};
run(Kind, {tests, []}, State) ->
    rebar_api:info("stale: changes detected but no ~ts affected", [label(Kind)]),
    {ok, State};
run(Kind, {tests, Tests}, State) ->
    Names = lists:join(",", Tests),
    rebar_api:info("stale: running affected ~ts: ~ts", [label(Kind), Names]),
    {Opts, _} = rebar_state:command_parsed_args(State),
    test(
        Kind,
        rebar_state:command_parsed_args(State, {[{option(Kind), lists:flatten(Names)} | Opts], []})
    ).

test(eunit, State) -> rebar_prv_eunit:do(State);
test(ct, State) -> rebar_prv_common_test:do(State).

option(eunit) -> module;
option(ct) -> suite.

label(eunit) -> "EUnit tests";
label(ct) -> "Common Test suites".
