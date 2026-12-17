# rebar3_stale

A rebar3 plugin that runs only tests affected by code changes, like `mix test --stale` for Erlang.

## Installation

Add the plugin to your `rebar.config`:

```erlang
{project_plugins, [rebar3_stale]}.
```

## Usage

Run only stale EUnit tests:

```shell
rebar3 stale eunit
```

Run only stale Common Test suites:

```shell
rebar3 stale ct
```

Force a full test run with `--all`:

```shell
rebar3 stale eunit --all
rebar3 stale ct --all
```

On the first run (no manifest exists), all tests are executed.

A run that fails leaves the manifest alone, so the same tests are selected
again until they pass.

## How It Works

1. Checksums every `.erl` and `.hrl` file under each application's `src`, `include` and `test`
2. Compares them with the manifest from the last passing run to find added, removed and edited files
3. Reads the dependencies of every file from its source
4. Follows them from the changed files to everything they reach
5. Runs the test modules among those (`*_tests`/`*_test` for EUnit, `*_SUITE` for CT)

A file depends on:

- every project module it calls or takes a `fun m:f/a` of
- every project module it names as any other atom, such as a module passed as
  a value, unless an application has the same name
- every project header it includes, matched by file name
- for a file under `test` that names a project application and calls a function
  with `start` in its name, the whole of that application, so a suite that
  boots it is selected on any change to it

The rules are wide on purpose. A test that did not need to run costs time;
a test that was skipped hides a failure.

EUnit and Common Test keep separate manifests, `.rebar3_stale_eunit` and
`.rebar3_stale_ct`, in the profile's build directory (`_build/test`).

## What Is Not Tracked

Use `--all` after changing any of these:

- files other than `.erl` and `.hrl`: `priv`, `*_SUITE_data`, `sys.config`, `rebar.config`, `rebar.lock`
- dependencies and `_checkouts`
- a module reached only through a name built at runtime, or named only in a config file
- an application a suite boots without naming it, such as one started as a
  dependency of another
- EUnit tests written inside a source module

Dependencies are followed all the way, so in a code base where most modules
reach each other, most tests are selected for most changes.

Requires OTP 27 or later.

## License

MIT
