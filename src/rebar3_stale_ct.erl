-module(rebar3_stale_ct).
-moduledoc "The `rebar3 stale ct` provider: runs only the stale Common Test suites.".

-behaviour(provider).

-export([init/1, do/1, format_error/1]).

-define(PROVIDER, ct).
-define(NAMESPACE, stale).
-define(DEPS, [{default, lock}]).

-doc false.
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

-doc false.
do(State) ->
    rebar3_stale_run:do(ct, State).

-doc false.
format_error(Reason) ->
    io_lib:format("~p", [Reason]).
