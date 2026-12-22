# AGENTS.md

`gw` is a zsh CLI for the gateways. Users install a release (see Releasing). Maintainers work
in a clone and run `./bin/gw` straight from it; there is nothing to build.

```zsh
./tests/run           # whole suite, no gateway needed
./tests/run deploy    # tests whose name contains "deploy"
./bin/gw --help
```

Tests run in parallel, one per CPU; set `GW_TEST_JOBS=1` to run them one by one. `GW_TRACE=1 ./bin/gw ...`
shows each ssh call.

Every change comes with a test, and the suite must pass.

## Layout

```
bin/gw                   entry point: loads lib/ and calls gw_main
lib/ui.zsh               palettes (C stdout, E stderr), icons (I), messages, gw_table
lib/runtime.zsh          exit hooks, Ctrl+C, unexpected-failure trap
lib/cli.zsh              command registry, gw_main, argument parsing
lib/help.zsh             gw --help and gw <command> --help
lib/suggest.zsh          "did you mean" (edit distance, prefixes)
lib/format.zsh           duration, size and path labels; gw_parse_duration
lib/completion.zsh       gw __complete, behind tab completion
lib/config.zsh           line-based files in ~/.config/gw
lib/gateway.zsh          aliases, gateway argument, session fallback
lib/activity.zsh         spinner, steps, gw_remote, gw_watch
lib/status.zsh           status table and states
lib/targets.zsh          target files and their backups during a deploy
lib/install.zsh          the gw block in ~/.zshrc, shared by install.sh and uninstall.sh
lib/release.zsh          daily check for a newer release, shared with gw doctor
lib/commands/<name>.zsh  one file per command, loaded automatically
lib/remote/<name>.sh     POSIX sh scripts run on the gateway
shell/gw.zsh             sourced by ~/.zshrc: gw function, prompt, completion
install.sh               links ~/.local/bin/gw and adds the ~/.zshrc block; uninstall.sh undoes it
get.sh                   downloads a release and runs its install.sh (used by gw update)
scripts/                 release packaging, the README release line, the README pictures, smoke.zsh
docs/                    README pictures
.github/workflows/       ci.yml (tests on push), release.yml (release on a v* tag)
tests/                   suite, helpers, fakes/local (ssh, npm), fakes/remote (systemctl, journalctl, mongo, ...)
```

## Adding a command

```zsh
gw_command ping \
  summary 'Check that a gateway answers' \
  usage '[gateway]' '' \
  flag '-q --quiet' 'Print nothing, only set the exit code' \
  flag '-c --count <n>' 'How many times to try (default 1)' \
  example 'gw ping alpha'

cmd_ping() {
  gw_parse_arguments ping "$@"
  gw_take_gateway ping
  gw_remote "Connecting to $gw_gateway" ping || exit 1
  gw_has_flag --quiet || gw_ok "$gw_gateway answers"
}

complete_ping() {
  gw_complete_gateway_then '' "$@"
}
```

- A flag with a `<placeholder>` takes a value; read it with `gw_flag_value --count 1` (sets `REPLY`).
- `gw_take_gateway` moves the gateway from `gw_arguments` to `gw_gateway`, or uses the session.
- A live view uses `gw_watch <seconds> <fetch> <show>`: it reruns both until Ctrl+C (see `status`, `devices`,
  `health`).
- Add the command to `GW_HELP_GROUPS` in `lib/help.zsh` and to `README.md`. A test checks both.

## Remote scripts

Call with `gw_remote <label> <script> [args...]`. Output lands in `gw_remote_output`, and errors are already
shown to the user. A script:

- prints results as tab-separated lines on stdout and errors as plain sentences on stderr;
- may print `progress: <text>` on stderr for the spinner;
- reads gateway paths only through `${GW_APPS_DIR:-/usr/jrd}`, `${GW_TABLES_DIR:-/media/sdcard/tables}`,
  `${GW_PROC_DIR:-/proc}`, `${GW_SYS_DIR:-/sys}`, `${GW_LOG_DIR:-/var/log}` and
  `${GW_MONGO_DB:-remote-transceiver-dev}` so tests can redirect them;
- never checks which gateway it runs on. Check for what differs (a file, a command, a permission) and fall back,
  so every gateway that has the same difference works;
- is POSIX sh, no bashisms. The tests run it with `dash` and check it with `dash -n`.

## Rules

- **Output:** results go to stdout; messages go to stderr through `gw_ok`, `gw_warn`, `gw_error`, `gw_note`,
  `gw_hint` and `gw_heading`. Use the `C`/`E` colours and `I` icons, never raw escape codes or emojis. Tables
  go through `gw_table`.
- **Errors say what to do next:** `gw_die_with_hint`. Wrong usage goes through `gw_usage_error` (exit 2).
- **Strict mode:** any command that fails outside `if`, `&&` or `||` stops gw with "This is a bug in gw".
  When failing is normal (a `grep` that finds nothing, a missing file), write `cmd || true` or test it
  in an `if`. Never call a function that may `gw_die` inside `$(...)`.
- **States:** a state the remote `status.sh` reports needs a line in `GW_STATES` (`lib/status.zsh`). A test
  checks it.
- **Cleanup:** `gw_on_exit <function>` runs on success, failure and Ctrl+C.
- **`gw session`** prints shell code on stdout, so nothing else may go there.
- **Names:** shared helpers are `gw_*`, helpers for one command are `<command>_*`. Never use `path` or
  `status` as variable names.
- **Examples:** use dummy data only: `alpha` (`td@alpha.local`), `bravo` (`td@bravo.local`) and made-up
  device ids.

## Tests

`tests/run` runs each `test_*` in a sandbox with its own `HOME`, fake repos and fake gateway. In the
sandbox, `ssh` runs remote scripts locally, and any address containing `unreachable` fails. Fixtures
(`given_*`), `run_gw` (fills `gw_stdout`, `gw_stderr`, `gw_exit`) and `assert_*` are in
`tests/helpers.zsh`. A remote tool a script needs goes in `tests/fakes/remote`, fed by a `given_*` fixture.
Real deploys and restarts aren't covered, so try those on a gateway before you merge.
`scripts/smoke.zsh <gateway>` runs every read-only command against a real gateway.

## Releasing

Run `scripts/smoke.zsh <gateway>` first, then push a tag like `v0.2.0` on `main`. The Release workflow runs the tests, packs the repo with
`scripts/package.sh` (adds `VERSION`, drops what `.gitattributes` marks `export-ignore`), publishes a GitHub
release, and sets the **Latest release:** line in README.md on `main` (`scripts/set-readme-release.sh`).

`get.sh` and `gw update` install a release into `~/.local/share/gw/<version>`, and `install.sh` points
`~/.local/share/gw/current` at it. `~/.zshrc` and `~/.local/bin/gw` go through `current`, so open terminals
keep working after an update. To work on gw, clone it and run `./install.sh` instead.

The pictures in `docs/` are real `gw` output against the test fakes. Redraw them with
`scripts/render-readme-svgs.zsh` after changing what `status`, `devices` or `health` print.
