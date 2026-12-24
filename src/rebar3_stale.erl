-module(rebar3_stale).
-moduledoc """
rebar3 plugin entry point. Registers the `stale eunit` and `stale ct`
providers.
""".

-export([init/1]).

-doc false.
init(State0) ->
    {ok, State1} = rebar3_stale_eunit:init(State0),
    {ok, State2} = rebar3_stale_ct:init(State1),
    {ok, State2}.
