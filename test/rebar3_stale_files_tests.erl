-module(rebar3_stale_files_tests).

-include_lib("eunit/include/eunit.hrl").

files_test_() ->
    {foreach, fun temp_dir/0, fun remove/1, [
        fun single_app/1,
        fun umbrella/1,
        fun umbrella_root/1,
        fun config/1,
        fun suite_data/1,
        fun glob_root/1,
        fun link_loop/1,
        fun scans/1
    ]}.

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

umbrella_root(Dir) ->
    ok = write(Dir, "apps/shop/src/cart.erl"),
    ok = write(Dir, "test/shop_SUITE.erl"),
    Project = rebar3_stale_files:project(state(Dir, [{~"shop", filename:join(Dir, "apps/shop")}])),
    ?_assertEqual(
        ["apps/shop/src/cart.erl", "test/shop_SUITE.erl"],
        rebar3_stale_files:paths(Project)
    ).

config(Dir) ->
    ok = write(Dir, "rebar.config"),
    ok = write(Dir, "rebar.lock"),
    ok = write(Dir, "apps/shop/rebar.config"),
    ok = write(Dir, "apps/shop/src/shop.app.src"),
    Project = rebar3_stale_files:project(state(Dir, [{~"shop", filename:join(Dir, "apps/shop")}])),
    Paths = rebar3_stale_files:paths(Project),
    [
        ?_assertEqual(
            ["apps/shop/rebar.config", "apps/shop/src/shop.app.src", "rebar.config", "rebar.lock"],
            Paths
        ),
        ?_assertEqual([], [Path || Path <- Paths, rebar3_stale_files:is_source(Path)]),
        ?_assertEqual(#{}, rebar3_stale_files:scans(Dir, Paths))
    ].

suite_data(Dir) ->
    ok = write(Dir, "test/db_SUITE.erl"),
    ok = write(Dir, "test/db_SUITE_data/fake_SUITE.erl"),
    Project = rebar3_stale_files:project(state(Dir, [{~"shop", Dir}])),
    ?_assertEqual(["test/db_SUITE.erl"], rebar3_stale_files:paths(Project)).

glob_root(Base) ->
    Dir = filename:join(Base, "w[1]{a}"),
    ok = write(Dir, "src/cart.erl"),
    Project = rebar3_stale_files:project(state(Dir, [{~"shop", Dir}])),
    ?_assertEqual(["src/cart.erl"], rebar3_stale_files:paths(Project)).

link_loop(Dir) ->
    ok = write(Dir, "src/cart.erl"),
    ok = write(Dir, "shared/limits.hrl"),
    ok = file:make_symlink("..", filename:join(Dir, "src/up")),
    ok = file:make_symlink("../shared/limits.hrl", filename:join(Dir, "src/limits.hrl")),
    Project = rebar3_stale_files:project(state(Dir, [{~"shop", Dir}])),
    ?_assertEqual(["src/cart.erl", "src/limits.hrl"], rebar3_stale_files:paths(Project)).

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
