-module(rebar3_stale_manifest).
-moduledoc """
The checksums of the sources as they were when a runner last passed.

EUnit and Common Test each keep their own manifest, so a run of one does
not mark a change as tested for the other.
""".

-export([path/2, load/2, save/3, checksums/2, changed/2]).

-export_type([checksums/0]).

-doc "A checksum per source path.".
-type checksums() :: #{file:filename() => binary()}.

-define(VERSION, 2).

-doc """
Where the manifest of a runner is kept under the build directory.

```erlang
1> rebar3_stale_manifest:path("_build/test", eunit).
"_build/test/.rebar3_stale_eunit"
```
""".
-spec path(file:filename(), eunit | ct) -> file:filename().
path(BaseDir, Kind) ->
    filename:join(BaseDir, ".rebar3_stale_" ++ atom_to_list(Kind)).

-doc "The saved manifest, or `none` when it is missing, unreadable or from another version.".
-spec load(file:filename(), eunit | ct) -> {ok, checksums()} | none.
load(BaseDir, Kind) ->
    case file:consult(path(BaseDir, Kind)) of
        {ok, [#{version := ?VERSION, checksums := Checksums}]} -> {ok, Checksums};
        _ -> none
    end.

-doc "Replaces the manifest of a runner.".
-spec save(file:filename(), eunit | ct, checksums()) -> ok.
save(BaseDir, Kind, Checksums) ->
    Path = path(BaseDir, Kind),
    ok = filelib:ensure_dir(Path),
    Term = #{version => ?VERSION, checksums => Checksums},
    <<Bin/binary>> = unicode:characters_to_binary(io_lib:format("~tp.~n", [Term])),
    ok = file:write_file(Path, Bin).

-doc "Checksums of `Paths`, which are relative to `Root`.".
-spec checksums(file:filename(), [file:filename()]) -> checksums().
checksums(Root, Paths) ->
    maps:from_list([{Path, checksum(filename:join(Root, Path))} || Path <- Paths]).

-doc """
The paths added, removed or edited between two manifests.

```erlang
1> rebar3_stale_manifest:changed(
       #{"a.erl" => ~"1", "b.erl" => ~"2"},
       #{"a.erl" => ~"1", "b.erl" => ~"3", "c.erl" => ~"4"}
   ).
["b.erl","c.erl"]
```
""".
-spec changed(checksums(), checksums()) -> [file:filename()].
changed(Old, Current) ->
    [
        Path
     || Path <- lists:usort(maps:keys(Old) ++ maps:keys(Current)),
        maps:get(Path, Old, none) =/= maps:get(Path, Current, none)
    ].

checksum(File) ->
    {ok, Content} = file:read_file(File),
    binary:encode_hex(crypto:hash(sha256, Content)).
