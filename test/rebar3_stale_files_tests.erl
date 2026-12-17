-module(rebar3_stale_files_tests).

-include_lib("eunit/include/eunit.hrl").

files_test_() ->
    {foreach, fun temp_dir/0, fun remove/1, [fun single_app/1, fun umbrella/1, fun scans/1]}.

single_app(Dir) ->
    ok = write(Dir, "src/cart.erl"),
    ok = write(Dir, "src/deep/price.erl"),
    ok = write(Dir, "include/limits.hrl"),
    ok = write(Dir, "test/cart_tests.erl"),
    ok = write(Dir, "priv/seed.erl"),
    ok = write(Dir, "src/notes.txt"),
    Project = rebar3_stale_files:project(state(Dir ++ "/.", [{~"shop", Dir}])),
    [
        ?_assertEqual(#{root => Dir, apps => [{shop, ""}]}, Project),
        ?_assertEqual(
            ["include/limits.hrl", "src/cart.erl", "src/deep/price.erl", "test/cart_tests.erl"],
            rebar3_stale_files:paths(Project)
        )
    ].

umbrella(Dir) ->
    ok = write(Dir, "apps/shop/src/cart.erl"),
    ok = write(Dir, "apps/bank/test/ledger_SUITE.erl"),
    Apps = [{~"shop", filename:join(Dir, "apps/shop")}, {~"bank", filename:join(Dir, "apps/bank")}],
    Project = rebar3_stale_files:project(state(Dir, Apps)),
    [
        ?_assertEqual(#{root => Dir, apps => [{shop, "apps/shop"}, {bank, "apps/bank"}]}, Project),
        ?_assertEqual(
            ["apps/bank/test/ledger_SUITE.erl", "apps/shop/src/cart.erl"],
            rebar3_stale_files:paths(Project)
        )
    ].

scans(Dir) ->
    ok = write(Dir, "src/cart.erl"),
    ?_assertMatch(
        #{"src/cart.erl" := #{names := [ok, total]}},
        rebar3_stale_files:scans(Dir, ["src/cart.erl"])
    ).

state(Root, Apps) ->
    State = rebar_state:set(rebar_state:new(), root_dir, Root),
    rebar_state:project_apps(State, [app(Name, Dir) || {Name, Dir} <- Apps]).

app(Name, Dir) ->
    {ok, App} = rebar_app_info:new(Name, "0.1.0", Dir),
    App.

write(Dir, Path) ->
    File = filename:join(Dir, Path),
    ok = filelib:ensure_dir(File),
    file:write_file(File, "total() -> ok.").

temp_dir() ->
    Name = "rebar3_stale_" ++ integer_to_list(erlang:unique_integer([positive])),
    Dir = filename:join(filename:basedir(user_cache, "rebar3_stale_tests"), Name),
    ok = filelib:ensure_path(Dir),
    Dir.

remove(Dir) ->
    file:del_dir_r(Dir).
