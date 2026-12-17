-module(rebar3_stale_manifest_tests).

-include_lib("eunit/include/eunit.hrl").

manifest_test_() ->
    {foreach, fun temp_dir/0, fun remove/1, [
        fun missing/1,
        fun roundtrip/1,
        fun latin1_path/1,
        fun kinds_apart/1,
        fun old_version/1,
        fun corrupt/1,
        fun edit/1,
        fun same_basename/1
    ]}.

missing(Dir) ->
    ?_assertEqual(none, rebar3_stale_manifest:load(Dir, eunit)).

roundtrip(Dir) ->
    Checksums = #{"src/cart.erl" => ~"AB12", "include/cart.hrl" => ~"CD34"},
    ok = rebar3_stale_manifest:save(Dir, eunit, Checksums),
    ?_assertEqual({ok, Checksums}, rebar3_stale_manifest:load(Dir, eunit)).

latin1_path(Dir) ->
    Checksums = #{"src/modèles/cart.erl" => ~"AB12"},
    ok = rebar3_stale_manifest:save(Dir, eunit, Checksums),
    ?_assertEqual({ok, Checksums}, rebar3_stale_manifest:load(Dir, eunit)).

kinds_apart(Dir) ->
    ok = rebar3_stale_manifest:save(Dir, eunit, #{"src/cart.erl" => ~"AB12"}),
    ?_assertEqual(none, rebar3_stale_manifest:load(Dir, ct)).

old_version(Dir) ->
    Old = #{version => 1, checksums => #{cart => ~"ab12"}},
    ok = file:write_file(rebar3_stale_manifest:path(Dir, ct), io_lib:format("~p.~n", [Old])),
    ?_assertEqual(none, rebar3_stale_manifest:load(Dir, ct)).

corrupt(Dir) ->
    ok = file:write_file(rebar3_stale_manifest:path(Dir, ct), "#{version =>"),
    ?_assertEqual(none, rebar3_stale_manifest:load(Dir, ct)).

edit(Dir) ->
    ok = write(Dir, "src/cart.erl", "total() -> 1."),
    Before = rebar3_stale_manifest:checksums(Dir, ["src/cart.erl"]),
    Same = rebar3_stale_manifest:checksums(Dir, ["src/cart.erl"]),
    ok = write(Dir, "src/cart.erl", "total() -> 2."),
    After = rebar3_stale_manifest:checksums(Dir, ["src/cart.erl"]),
    [
        ?_assertEqual([], rebar3_stale_manifest:changed(Before, Same)),
        ?_assertEqual(["src/cart.erl"], rebar3_stale_manifest:changed(Before, After))
    ].

same_basename(Dir) ->
    ok = write(Dir, "src/cart.erl", "total() -> 1."),
    ok = write(Dir, "include/cart.hrl", "-define(LIMIT, 10)."),
    Paths = ["include/cart.hrl", "src/cart.erl"],
    Before = rebar3_stale_manifest:checksums(Dir, Paths),
    ok = write(Dir, "include/cart.hrl", "-define(LIMIT, 11)."),
    After = rebar3_stale_manifest:checksums(Dir, Paths),
    ?_assertEqual(["include/cart.hrl"], rebar3_stale_manifest:changed(Before, After)).

changed_test() ->
    Old = #{"src/kept.erl" => ~"01", "src/edited.erl" => ~"02", "src/removed.erl" => ~"03"},
    Current = #{"src/kept.erl" => ~"01", "src/edited.erl" => ~"FF", "src/added.erl" => ~"04"},
    ?assertEqual(
        ["src/added.erl", "src/edited.erl", "src/removed.erl"],
        rebar3_stale_manifest:changed(Old, Current)
    ).

write(Dir, Path, Content) ->
    File = filename:join(Dir, Path),
    ok = filelib:ensure_dir(File),
    file:write_file(File, Content).

temp_dir() ->
    Name = "rebar3_stale_" ++ integer_to_list(erlang:unique_integer([positive])),
    Dir = filename:join(filename:basedir(user_cache, "rebar3_stale_tests"), Name),
    ok = filelib:ensure_path(Dir),
    Dir.

remove(Dir) ->
    file:del_dir_r(Dir).
