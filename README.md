# 🛠️ gateway-dev-cli

`gw` deploys, inspects and restarts services on gateways straight from the terminal on your Mac,
without logging in to the gateway over ssh.

## 💡 How it works

- **Gateways** have short names you choose. `gw alias td@alpha.local alpha` saves `alpha`; in this
  README `alpha` is just an example name. A full ssh address such as `td@jerzy.local` works without an alias too.
- **Services** come from your own repos. `gw link rest-api ~/repos/td1023-rest` tells gw where the repo is;
  gw does not search the disk.
- **`gw deploy`** builds the repo as it is on your Mac, current branch with uncommitted changes, by running its
  own `npm run deploy` pointed at the gateway. `rest-api@v1.38.0` deploys an exact commit or tag instead.
  A repo with an `.nvmrc` is built with that Node from nvm. `--follow` then restarts what did not restart and
  follows the logs.
- **Everything else** (`status`, `logs`, `devices`, `health`, `restart`) runs over ssh and prints the result here.

## 📦 Install

**Latest release:** [v0.7.0](https://github.com/Transmission-Dynamics/gateway-dev-cli/releases/tag/v0.7.0)

You need zsh, `git`, `npm`, ssh keys for the gateways, and access to this repo. Sign in once with `gh auth login`, then:

```zsh
gh api repos/Transmission-Dynamics/gateway-dev-cli/contents/get.sh -H 'Accept: application/vnd.github.raw' | zsh
```

Open a new terminal and run `gw doctor` to check the setup. Update with `gw update`; gw looks for a
new release once a day and tells you when there is one. Remove with
`~/.local/share/gw/current/uninstall.sh` (your config is kept).

## 🔧 Set up once

```zsh
gw alias td@jerzy.local jerzy                                   # a short name for each gateway you use
gw link rest-api ~/repos/td1023-rest                            # where each service's repo is
gw target add rest-api ~/repos/td1023-rest/scripts/target       # the file its npm run deploy reads the gateway from
```

`gw doctor` tells you what is still missing.

## 🚀 Use

```zsh
gw session alpha                 # this terminal now uses alpha, so commands below need no gateway
gw deploy rest-api frontend      # build both from your repos and deploy them
gw pull transceiver              # install the newest test build (last push to the test branch)
gw pull rest-api@stable          # install the prod build instead
gw logs rest-api                 # stream rest-api logs live
gw devices --watch               # live list of devices in range, with pending tasks
gw health                        # CPU, memory and disk as bars
gw session off                   # stop using alpha in this terminal
```

Without a session, name the gateway each time: `gw status jerzy`.

**`gw status`** shows what runs on a gateway: the deployed commit, when and by whom, and whether it is up.
Name several gateways with commas to compare them side by side: `gw status manta,jerzy,piotr transceiver rest-api`.

![gw status alpha: rest-api deployed today by Adilet Baimyrza, transceiver deployed 4 days ago and running, frontend in a crash loop](docs/status.svg)

**`gw devices`** lists the devices in range: signal, when each was last seen, and tasks waiting for it.

![gw devices alpha: five devices with signal, last seen and pending tasks](docs/devices.svg)

**`gw health`** shows CPU, memory and disks at a glance, then the journal, temperature, clock sync and memory per
service.

![gw health alpha: CPU, memory, SD card and system disk as bars, memory at 78% in yellow](docs/health.svg)

Run `gw --help` for all commands and `gw <command> --help` for options and examples.

## ⌨️ Commands

The gateway is an alias or an ssh address. Inside a session you can leave it out.

| Command                             | Does                                                              |
| ----------------------------------- | ----------------------------------------------------------------- |
| `gw session <gateway>`              | Use a gateway in this terminal; `gw session off` ends it          |
| `gw status [gateway]`               | Deployed commit, author and state; `a,b` for several gateways     |
| `gw history [gateway] [service...]` | Recent deploys made with gw: when, which commit, by whom          |
| `gw devices [gateway]`              | Devices the gateway can connect to, with signal and pending tasks |
| `gw submodules [gateway]`           | Submodule versions each service was built with                    |
| `gw health [gateway]`               | CPU, memory, disks, temperature, memory per service; `--watch`    |
| `gw logs [gateway] [service...]`    | Follow the logs of any service; `--since 10m`, `--no-follow`      |
| `gw deploy [gateway] <service>...`  | Deploy your working copy, or `service@tag` for an exact commit    |
| `gw pull [gateway] <service>...`    | Install the CI build from AWS; `service@stable` for the prod one  |
| `gw restart [gateway] <service>...` | Restart services                                                  |
| `gw claim [gateway] [service...]`   | Show others you are using services; `--for 2h`, `--release`       |
| `gw ssh [gateway] [command]`        | Open a shell or run a command                                     |
| `gw alias`, `gw link`, `gw target`  | Manage gateways, repos and target files                           |
| `gw doctor`                         | Check your setup                                                  |
| `gw update [version]`               | Update gw to the latest release, or to the version given          |

💡 Add `--dry-run` to `gw deploy` to see the plan without changing anything.

## 🗂️ Config

Plain text files in `~/.config/gw/`, editable by hand:

| File      | Line                      |
| --------- | ------------------------- |
| `aliases` | `<name> <address>`        |
| `repos`   | `<service> <repo path>`   |
| `targets` | `<name> <path> [ENV_VAR]` |

Paths cannot contain spaces.

Environment variables:

| Variable                  | Does                                                         |
| ------------------------- | ------------------------------------------------------------ |
| `NO_COLOR`                | No colours                                                   |
| `GW_COLOR=always\|never`  | Force colours on or off (default: on in a terminal)          |
| `GW_EMOJI=never`          | Plain symbols instead of emoji                               |
| `GW_TRACE=1`              | Show each ssh call gw makes                                  |
| `GW_NOTIFY_AFTER=<secs>`  | Notify when a deploy takes at least this long (default 60)   |

gw keeps a few files of its own on each gateway, next to the service in `/usr/jrd/<service>/`:

| File               | Holds                                                   |
| ------------------ | ------------------------------------------------------- |
| `.gw-deployed-by`  | Who made the last deploy, for DEPLOYED BY in gw status |
| `.gw-deploy-log`   | The last 50 deploys made with gw, for gw history        |
| `.gw-claim`        | The current claim, from gw claim                        |

## 🩺 Troubleshooting

- **A command cannot reach the gateway, or ssh asks for a password:** run `gw doctor`. It names each gateway
  that refuses your key and prints the fix, usually `ssh-copy-id <address>`.
- **"Another gw deploy of … is running":** a deploy of that repo is still running in another terminal. Wait,
  or stop it with the `kill` command shown. A lock left by a crashed run is cleared by itself.
- **"Restoring …, left over from an interrupted deploy":** a deploy was killed before it could put the target
  file back. gw restores it before the next deploy; nothing else to do.
- **DEPLOYED BY shows `-`:** that deploy was not made with `gw deploy`, or it was replaced since.
- **A commit ends in `+` in gw status:** it was deployed with uncommitted changes on top.
- **To see what gw runs on the gateway:** add `GW_TRACE=1` in front of the command.

🤝 Working on gw itself, or an AI agent making changes? Read [AGENTS.md](AGENTS.md) first.
