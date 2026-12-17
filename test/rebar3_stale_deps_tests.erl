-module(rebar3_stale_deps_tests).

-include_lib("eunit/include/eunit.hrl").

-define(APPS, [{shop, ""}]).

scan_call_test() ->
    Scan = rebar3_stale_deps:scan(~"go() -> cart:total(basket)."),
    ?assertEqual(
        #{calls => [cart], names => [basket, go, total], includes => [], starts => false}, Scan
    ).

scan_start_test() ->
    ?assertMatch(#{starts := true}, rebar3_stale_deps:scan(~"go() -> ensure_all_started(shop).")),
    ?assertMatch(#{starts := true}, rebar3_stale_deps:scan(~"go() -> shop_sup:start_link().")),
    ?assertMatch(#{starts := false}, rebar3_stale_deps:scan(~"go() -> {started, restart}.")).

scan_include_test() ->
    Source =
        ~"""
    -include("limits.hrl").
    -include_lib("shop/include/prices.hrl").
    """,
    ?assertMatch(#{includes := ["limits.hrl", "prices.hrl"]}, rebar3_stale_deps:scan(Source)).

scan_split_include_test() ->
    Source = ~"-include(\"lim\" \"its.hrl\").",
    ?assertMatch(#{includes := ["limits.hrl"]}, rebar3_stale_deps:scan(Source)).

scan_broken_test() ->
    ?assertEqual(all, rebar3_stale_deps:scan(~"go() -> \"unterminated.")).

scan_latin1_test() ->
    ?assertMatch(#{names := [go, ok]}, rebar3_stale_deps:scan(<<(~"go() -> ok. % ")/binary, 233>>)).

direct_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "test/cart_tests.erl" => ~"total_test() -> 1 = cart:total()."
    }),
    ?assertEqual(
        ["src/cart.erl", "test/cart_tests.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

unrelated_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "src/stock.erl" => ~"count() -> 2.",
        "test/stock_tests.erl" => ~"count_test() -> 2 = stock:count()."
    }),
    ?assertEqual(["src/cart.erl"], rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)).

transitive_test() ->
    Scans = scans(#{
        "src/price.erl" => ~"of(_) -> 1.",
        "src/cart.erl" => ~"total() -> price:of(item).",
        "test/cart_tests.erl" => ~"total_test() -> 1 = cart:total()."
    }),
    ?assertEqual(
        ["src/cart.erl", "src/price.erl", "test/cart_tests.erl"],
        rebar3_stale_deps:affected(["src/price.erl"], Scans, ?APPS)
    ).

cycle_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.\nrestock() -> stock:count().",
        "src/stock.erl" => ~"count() -> 2.\nreserved() -> cart:total().",
        "test/cart_tests.erl" => ~"total_test() -> 1 = cart:total().",
        "test/stock_tests.erl" => ~"reserved_test() -> 1 = stock:reserved()."
    }),
    ?assertEqual(
        ["src/cart.erl", "src/stock.erl", "test/cart_tests.erl", "test/stock_tests.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ),
    ?assertEqual(
        ["src/cart.erl", "src/stock.erl", "test/cart_tests.erl", "test/stock_tests.erl"],
        rebar3_stale_deps:affected(["src/stock.erl"], Scans, ?APPS)
    ).

header_test() ->
    Scans = scans(#{
        "include/limits.hrl" => ~"-define(LIMIT, 10).",
        "src/cart.erl" => ~"-include(\"limits.hrl\").\nlimit() -> ?LIMIT.",
        "src/stock.erl" => ~"count() -> 2.",
        "test/cart_tests.erl" => ~"limit_test() -> 10 = cart:limit()."
    }),
    ?assertEqual(
        ["include/limits.hrl", "src/cart.erl", "test/cart_tests.erl"],
        rebar3_stale_deps:affected(["include/limits.hrl"], Scans, ?APPS)
    ).

header_chain_test() ->
    Scans = scans(#{
        "include/base.hrl" => ~"-define(BASE, 1).",
        "include/limits.hrl" => ~"-include(\"base.hrl\").\n-define(LIMIT, ?BASE).",
        "src/cart.erl" => ~"-include(\"limits.hrl\").\nlimit() -> ?LIMIT."
    }),
    ?assertEqual(
        ["include/base.hrl", "include/limits.hrl", "src/cart.erl"],
        rebar3_stale_deps:affected(["include/base.hrl"], Scans, ?APPS)
    ).

same_name_test() ->
    Scans = scans(#{
        "include/cart.hrl" => ~"-define(LIMIT, 10).",
        "src/cart.erl" => ~"total() -> 1.",
        "src/stock.erl" => ~"-include(\"cart.hrl\").\ncount() -> ?LIMIT."
    }),
    ?assertEqual(
        ["include/cart.hrl", "src/stock.erl"],
        rebar3_stale_deps:affected(["include/cart.hrl"], Scans, ?APPS)
    ).

fun_ref_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "src/routes.erl" => ~"handler() -> fun cart:total/0.",
        "test/routes_tests.erl" => ~"handler_test() -> 1 = (routes:handler())()."
    }),
    ?assertEqual(
        ["src/cart.erl", "src/routes.erl", "test/routes_tests.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

module_value_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "src/runner.erl" => ~"run(Module) -> Module:total().",
        "test/runner_tests.erl" => ~"run_test() -> 1 = runner:run(cart)."
    }),
    ?assertEqual(
        ["src/cart.erl", "test/runner_tests.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

macro_module_test() ->
    Scans = scans(#{
        "include/repo.hrl" => ~"-define(REPO, cart).",
        "src/cart.erl" => ~"total() -> 1.",
        "test/repo_tests.erl" => ~"-include(\"repo.hrl\").\ntotal_test() -> 1 = ?REPO:total()."
    }),
    ?assertEqual(
        ["include/repo.hrl", "src/cart.erl", "test/repo_tests.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

booted_app_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "test/api_SUITE.erl" => ~"init_per_suite(C) -> application:ensure_all_started(shop), C."
    }),
    ?assertEqual(
        ["src/cart.erl", "test/api_SUITE.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

macro_app_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "test/api_SUITE.erl" =>
            ~"-define(APP, shop).\ninit_per_suite(C) -> application:ensure_all_started(?APP), C."
    }),
    ?assertEqual(
        ["src/cart.erl", "test/api_SUITE.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

test_env_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "src/stock.erl" => ~"count() -> application:get_env(shop, count, 2).",
        "test/stock_tests.erl" =>
            ~"count_test() -> application:set_env(shop, count, 3), 3 = stock:count()."
    }),
    ?assertEqual(["src/cart.erl"], rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)).

own_app_env_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "src/stock.erl" => ~"count() -> application:get_env(shop, count, 2).",
        "test/stock_tests.erl" => ~"count_test() -> 2 = stock:count()."
    }),
    ?assertEqual(["src/cart.erl"], rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)).

app_atom_test() ->
    Scans = scans(#{
        "src/shop.erl" => ~"open() -> ok.",
        "src/stock.erl" => ~"count() -> application:get_env(shop, count, 2).",
        "test/stock_tests.erl" => ~"count_test() -> 2 = stock:count()."
    }),
    ?assertEqual(["src/shop.erl"], rebar3_stale_deps:affected(["src/shop.erl"], Scans, ?APPS)).

app_named_module_test() ->
    Scans = scans(#{
        "src/shop.erl" => ~"open() -> ok.",
        "src/cart.erl" => ~"total() -> 1.",
        "test/shop_tests.erl" => ~"open_test() -> ok = shop:open()."
    }),
    ?assertEqual(["src/cart.erl"], rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)).

umbrella_test() ->
    Apps = [{shop, "apps/shop"}, {bank, "apps/bank"}],
    Scans = scans(#{
        "apps/shop/src/cart.erl" => ~"total() -> 1.",
        "apps/bank/src/ledger.erl" => ~"sum() -> 2.",
        "apps/shop/test/shop_SUITE.erl" => ~"init_per_suite(C) -> application:start(shop), C.",
        "apps/bank/test/bank_SUITE.erl" => ~"init_per_suite(C) -> application:start(bank), C."
    }),
    ?assertEqual(
        ["apps/shop/src/cart.erl", "apps/shop/test/shop_SUITE.erl"],
        rebar3_stale_deps:affected(["apps/shop/src/cart.erl"], Scans, Apps)
    ).

deleted_test() ->
    Scans = scans(#{"test/cart_tests.erl" => ~"total_test() -> 1 = cart:total()."}),
    ?assertEqual(
        ["src/cart.erl", "test/cart_tests.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

unreadable_test() ->
    Scans = scans(#{
        "src/cart.erl" => ~"total() -> 1.",
        "test/odd_tests.erl" => ~"odd_test() -> \"unterminated."
    }),
    ?assertEqual(
        ["src/cart.erl", "test/odd_tests.erl"],
        rebar3_stale_deps:affected(["src/cart.erl"], Scans, ?APPS)
    ).

root_test_test() ->
    Scans = scans(#{
        "apps/shop/src/cart.erl" => ~"total() -> 1.",
        "test/shop_SUITE.erl" => ~"init_per_suite(C) -> application:ensure_all_started(shop), C."
    }),
    ?assertEqual(
        ["apps/shop/src/cart.erl", "test/shop_SUITE.erl"],
        rebar3_stale_deps:affected(["apps/shop/src/cart.erl"], Scans, [{shop, "apps/shop"}])
    ).

eunit_tests_test() ->
    Paths = [
        "include/limits.hrl",
        "src/cart.erl",
        "test/cart_tests.erl",
        "test/cart_checks.erl",
        "test/stock_tests.erl",
        "test/api_SUITE.erl"
    ],
    ?assertEqual(["cart", "cart_checks", "stock_tests"], rebar3_stale_deps:tests(eunit, Paths)).

ct_tests_test() ->
    Paths = ["include/api_SUITE.hrl", "test/cart_tests.erl", "apps/shop/test/api_SUITE.erl"],
    ?assertEqual(["apps/shop/test/api_SUITE"], rebar3_stale_deps:tests(ct, Paths)).

scans(Sources) ->
    maps:map(fun(_Path, Source) -> rebar3_stale_deps:scan(Source) end, Sources).
