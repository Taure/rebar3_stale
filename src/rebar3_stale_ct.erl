-module(rebar3_stale_ct).

-behaviour(provider).

-export([init/1, do/1, format_error/1]).

-define(PROVIDER, ct).
-define(NAMESPACE, stale).
-define(DEPS, [{default, app_discovery}]).

init(State) ->
    Provider = providers:create([
        {name, ?PROVIDER},
        {namespace, ?NAMESPACE},
        {module, ?MODULE},
        {bare, true},
        {deps, ?DEPS},
        {profiles, [test]},
        {example, "rebar3 stale ct"},
        {opts, [
            {all, $a, "all", boolean, "Run all tests, ignoring stale detection"}
        ]},
        {short_desc, "Run only stale Common Test suites"},
        {desc,
            "Detects which modules changed since the last successful test run "
            "and only runs affected Common Test suites."}
    ]),
    {ok, rebar_state:add_provider(State, Provider)}.

do(State) ->
    rebar3_stale_run:do(ct, State).

format_error(Reason) ->
    io_lib:format("~p", [Reason]).
