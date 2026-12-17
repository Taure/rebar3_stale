-module(rebar3_stale_SUITE).

-include_lib("stdlib/include/assert.hrl").

-export([all/0, groups/0, suite/0, init_per_testcase/2, end_per_testcase/2]).
-export([
    unchanged/1,
    failed_rerun/1,
    kinds_apart/1,
    header_change/1,
    cycle/1,
    indirect_ref/1,
    booted_app/1,
    config_change/1,
    umbrella_root/1,
    test_dep/1,
    all_flag/1
]).

all() ->
    [{group, project}].

groups() ->
    [
        {project, [parallel], [
            unchanged,
            failed_rerun,
            kinds_apart,
            header_change,
            cycle,
            indirect_ref,
            booted_app,
            config_change,
            umbrella_root,
            test_dep,
            all_flag
        ]}
    ].

suite() ->
    [{timetrap, {minutes, 5}}].

init_per_testcase(Case, Config) ->
    Dir = filename:join(proplists:get_value(priv_dir, Config), atom_to_list(Case)),
    ok = write(Dir, project(Case)),
    ok = plugin(Dir),
    {0, _} = stale(Dir, ["eunit"]),
    {0, _} = stale(Dir, ["ct"]),
    [{dir, Dir} | Config].

end_per_testcase(_Case, _Config) ->
    ok.

unchanged(Config) ->
    Dir = proplists:get_value(dir, Config),
    {0, EUnit} = stale(Dir, ["eunit"]),
    {0, CT} = stale(Dir, ["ct"]),
    ?assertEqual(none, selected(EUnit)),
    ?assertEqual(none, selected(CT)),
    ?assertNotEqual(nomatch, string:find(EUnit, "no changes detected")),
    ?assertNotEqual(nomatch, string:find(CT, "no changes detected")).

failed_rerun(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "src/cart.erl", "X * 2", "X * 3"),
    {1, First} = stale(Dir, ["eunit"]),
    {1, Second} = stale(Dir, ["eunit"]),
    ?assertEqual([~"cart", ~"cart_checks", ~"stock"], selected(First)),
    ?assertEqual([~"cart", ~"cart_checks", ~"stock"], selected(Second)),
    ok = edit(Dir, "src/cart.erl", "X * 3", "X * 2"),
    {0, Fixed} = stale(Dir, ["eunit"]),
    ?assertEqual(none, selected(Fixed)).

kinds_apart(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "src/cart.erl", "X * 2", "X + X"),
    {0, EUnit} = stale(Dir, ["eunit"]),
    {0, CT} = stale(Dir, ["ct"]),
    ?assertEqual([~"cart", ~"cart_checks", ~"stock"], selected(EUnit)),
    ?assertEqual([~"test/boot_SUITE", ~"test/cart_SUITE"], selected(CT)).

header_change(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "include/limits.hrl", "10", "11"),
    {1, Output} = stale(Dir, ["eunit"]),
    ?assertEqual([~"price", ~"routes"], selected(Output)).

cycle(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "src/stock.erl", "X + 1", "1 + X"),
    {0, Output} = stale(Dir, ["eunit"]),
    ?assertEqual([~"cart", ~"cart_checks", ~"stock"], selected(Output)).

indirect_ref(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "src/price.erl", "?LIMIT.", "?LIMIT + 1."),
    {1, Output} = stale(Dir, ["eunit"]),
    ?assertEqual([~"price", ~"routes"], selected(Output)).

booted_app(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "src/audit.erl", "ok.", "done."),
    {0, EUnit} = stale(Dir, ["eunit"]),
    {0, CT} = stale(Dir, ["ct"]),
    ?assertEqual([~"audit"], selected(EUnit)),
    ?assertEqual([~"test/boot_SUITE"], selected(CT)).

config_change(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "rebar.config", "{deps, []}.", "{deps, []}.\n"),
    {0, First} = stale(Dir, ["eunit"]),
    {0, Second} = stale(Dir, ["eunit"]),
    ?assertNotEqual(nomatch, string:find(First, "stale: rebar.config changed")),
    ?assertNotEqual(nomatch, string:find(First, "5 tests, 0 failures")),
    ?assertNotEqual(nomatch, string:find(Second, "no changes detected")).

umbrella_root(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "apps/shop/src/cart.erl", "X * 2", "X * 3"),
    {1, EUnit} = stale(Dir, ["eunit"]),
    {1, CT} = stale(Dir, ["ct"]),
    ?assertEqual([~"cart", ~"shop_tests"], selected(EUnit)),
    ?assertEqual([~"test/shop_SUITE"], selected(CT)).

test_dep(Config) ->
    Dir = proplists:get_value(dir, Config),
    ok = edit(Dir, "src/cart.erl", "X * 2", "X + X"),
    {0, EUnit} = stale(Dir, ["eunit"]),
    {0, CT} = stale(Dir, ["ct"]),
    ?assertEqual([~"cart"], selected(EUnit)),
    ?assertEqual([~"test/cart_SUITE"], selected(CT)),
    ?assertNotEqual(nomatch, string:find(EUnit, "1 tests, 0 failures")),
    ?assertNotEqual(nomatch, string:find(CT, "All 1 tests passed")),
    ?assertNot(filelib:is_file(filename:join(Dir, "rebar.lock"))).

all_flag(Config) ->
    Dir = proplists:get_value(dir, Config),
    {0, EUnit} = stale(Dir, ["eunit", "--all"]),
    {0, CT} = stale(Dir, ["ct", "--all"]),
    ?assertNotEqual(nomatch, string:find(EUnit, "5 tests, 0 failures")),
    ?assertNotEqual(nomatch, string:find(CT, "All 2 tests passed")).

project(umbrella_root) ->
    #{
        "rebar.config" =>
            ~"""
        {erl_opts, [debug_info]}.
        {deps, []}.
        {project_plugins, [rebar3_stale]}.
        """,
        "apps/shop/src/shop.app.src" =>
            ~"""
        {application, shop, [
            {description, "rebar3_stale fixture"},
            {vsn, "0.1.0"},
            {registered, []},
            {applications, [kernel, stdlib]},
            {env, []},
            {modules, []}
        ]}.
        """,
        "apps/shop/src/cart.erl" =>
            ~"""
        -module(cart).
        -export([total/1]).
        total(X) -> X * 2.
        """,
        "test/shop_tests.erl" =>
            ~"""
        -module(shop_tests).
        -include_lib("eunit/include/eunit.hrl").
        total_test() -> ?assertEqual(4, cart:total(2)).
        """,
        "test/shop_SUITE.erl" =>
            ~"""
        -module(shop_SUITE).
        -export([all/0, total/1]).
        all() -> [total].
        total(_Config) -> 4 = cart:total(2).
        """
    };
project(test_dep) ->
    #{
        "rebar.config" =>
            ~"""
        {erl_opts, [debug_info]}.
        {deps, []}.
        {profiles, [{test, [{deps, [stale_fixture_dep]}]}]}.
        {project_plugins, [rebar3_stale]}.
        """,
        "_checkouts/stale_fixture_dep/src/stale_fixture_dep.app.src" =>
            ~"""
        {application, stale_fixture_dep, [
            {description, "rebar3_stale fixture test dependency"},
            {vsn, "0.1.0"},
            {registered, []},
            {applications, [kernel, stdlib]},
            {env, []},
            {modules, []}
        ]}.
        """,
        "_checkouts/stale_fixture_dep/src/stale_fixture_dep.erl" =>
            ~"""
        -module(stale_fixture_dep).
        -export([expected/1]).
        expected(X) -> X + X.
        """,
        "src/shop.app.src" =>
            ~"""
        {application, shop, [
            {description, "rebar3_stale fixture"},
            {vsn, "0.1.0"},
            {registered, []},
            {applications, [kernel, stdlib]},
            {env, []},
            {modules, []}
        ]}.
        """,
        "src/cart.erl" =>
            ~"""
        -module(cart).
        -export([total/1]).
        total(X) -> X * 2.
        """,
        "test/cart_tests.erl" =>
            ~"""
        -module(cart_tests).
        -include_lib("eunit/include/eunit.hrl").
        total_test() -> ?assertEqual(stale_fixture_dep:expected(2), cart:total(2)).
        """,
        "test/cart_SUITE.erl" =>
            ~"""
        -module(cart_SUITE).
        -export([all/0, total/1]).
        all() -> [total].
        total(_Config) -> true = stale_fixture_dep:expected(2) =:= cart:total(2).
        """
    };
project(_Case) ->
    #{
        "rebar.config" =>
            ~"""
        {erl_opts, [debug_info]}.
        {deps, []}.
        {project_plugins, [rebar3_stale]}.
        """,
        "src/shop.app.src" =>
            ~"""
        {application, shop, [
            {description, "rebar3_stale fixture"},
            {vsn, "0.1.0"},
            {registered, []},
            {applications, [kernel, stdlib]},
            {env, []},
            {modules, []}
        ]}.
        """,
        "include/limits.hrl" =>
            ~"""
        -define(LIMIT, 10).
        """,
        "src/cart.erl" =>
            ~"""
        -module(cart).
        -export([total/1, restock/1]).
        total(X) -> X * 2.
        restock(X) -> stock:count(X).
        """,
        "src/stock.erl" =>
            ~"""
        -module(stock).
        -export([count/1, reserved/1]).
        count(X) -> X + 1.
        reserved(X) -> cart:total(X).
        """,
        "src/price.erl" =>
            ~"""
        -module(price).
        -include("limits.hrl").
        -export([limit/0]).
        limit() -> ?LIMIT.
        """,
        "src/routes.erl" =>
            ~"""
        -module(routes).
        -export([handler/0]).
        handler() -> fun price:limit/0.
        """,
        "src/audit.erl" =>
            ~"""
        -module(audit).
        -export([log/0]).
        log() -> ok.
        """,
        "test/cart_tests.erl" =>
            ~"""
        -module(cart_tests).
        -include_lib("eunit/include/eunit.hrl").
        total_test() -> ?assertEqual(4, cart:total(2)).
        """,
        "test/cart_checks.erl" =>
            ~"""
            -module(cart_checks).
            -include_lib("eunit/include/eunit.hrl").
            restock_test() -> ?assertEqual(3, cart:restock(cart:total(1))).
            """,
        "test/stock_tests.erl" =>
            ~"""
        -module(stock_tests).
        -include_lib("eunit/include/eunit.hrl").
        reserved_test() -> ?assertEqual(4, stock:reserved(2)).
        """,
        "test/price_tests.erl" =>
            ~"""
        -module(price_tests).
        -include_lib("eunit/include/eunit.hrl").
        limit_test() -> ?assertEqual(10, price:limit()).
        """,
        "test/routes_tests.erl" =>
            ~"""
        -module(routes_tests).
        -include_lib("eunit/include/eunit.hrl").
        handler_test() -> ?assertEqual(10, (routes:handler())()).
        """,
        "test/cart_SUITE.erl" =>
            ~"""
        -module(cart_SUITE).
        -export([all/0, total/1]).
        all() -> [total].
        total(_Config) -> 4 = cart:total(2).
        """,
        "test/boot_SUITE.erl" =>
            ~"""
        -module(boot_SUITE).
        -export([all/0, loaded/1]).
        all() -> [loaded].
        loaded(_Config) ->
            {ok, _} = application:ensure_all_started(shop).
        """
    }.

plugin(Dir) ->
    Source = filename:join(code:lib_dir(rebar3_stale), "src"),
    Checkout = filename:join(Dir, "_checkouts/rebar3_stale"),
    Files = maps:from_list([
        {filename:join("src", filename:basename(File)), content(File)}
     || File <- filelib:wildcard(filename:join(Source, "*"))
    ]),
    write(Checkout, Files#{"rebar.config" => ~"{erl_opts, [debug_info]}.\n"}).

content(File) ->
    {ok, Content} = file:read_file(File),
    Content.

write(Dir, Files) ->
    [ok] = lists:usort([write(Dir, Path, Content) || Path := Content <- Files]),
    ok.

write(Dir, Path, Content) ->
    File = filename:join(Dir, Path),
    ok = filelib:ensure_dir(File),
    file:write_file(File, Content).

%% rebar3 recompiles on a newer mtime, which has one-second resolution.
edit(Dir, Path, From, To) ->
    timer:sleep(1100),
    File = filename:join(Dir, Path),
    Before = content(File),
    After = iolist_to_binary(string:replace(Before, From, To)),
    ?assertNotEqual(Before, After),
    file:write_file(File, After).

stale(Dir, Args) ->
    Port = open_port({spawn_executable, os:find_executable("rebar3")}, [
        {cd, Dir},
        {args, ["stale" | Args]},
        exit_status,
        stderr_to_stdout,
        binary
    ]),
    {Status, Output} = collect(Port, []),
    ct:log("rebar3 stale ~ts -> ~b~n~ts", [lists:join(" ", Args), Status, Output]),
    {Status, Output}.

collect(Port, Output) ->
    receive
        {Port, {data, Data}} -> collect(Port, [Data | Output]);
        {Port, {exit_status, Status}} -> {Status, iolist_to_binary(lists:reverse(Output))}
    after timer:minutes(2) ->
        true = port_close(Port),
        ct:fail({rebar3_hung, iolist_to_binary(lists:reverse(Output))})
    end.

selected(Output) ->
    case
        re:run(Output, "stale: running affected [^:]+: (\\S+)", [{capture, all_but_first, binary}])
    of
        {match, [Names]} -> binary:split(Names, ~",", [global]);
        nomatch -> none
    end.
