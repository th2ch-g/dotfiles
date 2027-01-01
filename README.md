# dotfiles

![last-commit](https://img.shields.io/github/last-commit/th2ch-g/dotfiles)
![license](https://img.shields.io/github/license/th2ch-g/dotfiles)
![repo-size](https://img.shields.io/github/repo-size/th2ch-g/dotfiles)

<!-- TOC GFM -->

- [Install](#install)
  - [Quick start (interactive)](#quick-start-interactive)
  - [Parallel execution and resume](#parallel-execution-and-resume)
  - [For me](#for-me)
  - [For Guest](#for-guest)
  - [From Dockerfile](#from-dockerfile)
    - [Case1: Pull from ghcr](#case1-pull-from-ghcr)
    - [Case2: Build locally](#case2-build-locally)
- [set-url for commit](#set-url-for-commit)
- [Update](#update)
- [Add release](#add-release)
- [Delete release (not recommended)](#delete-release-not-recommended)
- [Development setup](#development-setup)

<!-- /TOC -->

## Install

### Quick start (interactive)

Bootstrap with a single `curl ... | bash` command (rustup-style). Choose a
profile, how to fetch the repo if needed, and optional developer setup:

```shell
curl -fsSL https://raw.githubusercontent.com/th2ch-g/dotfiles/main/setup.sh | bash
```

- Fetch method: `HTTPS clone`, `SSH clone`, or `ZIP download` (no git history —
  the "without git" path).
- Profiles: `full` (everything for this machine), `standard` (core tools),
  `guest` (link-only), `customize` (toggle each component), or
  [`update`](#update) (installed tools and package sync).
- On macOS, `full` selects [`--macos`, `--dockutil` and `--google-ime`](macos/README.md).
  **`--dockutil` replaces all Dock items.** Use `customize` to select each
  independently.
- Prerequisites: missing `git` / `zsh` / `unzip` can be installed on the spot
  after a confirmation prompt (Linux: apt/dnf/pacman/zypper/apk via sudo;
  macOS: `xcode-select --install`).
- Developer setup (git checkouts only): optionally switch `origin` to SSH and
  run `make setup` (pre-commit hooks).
- Install location: defaults to `~/works/dotfiles`; override with
  `SETUP_DIR=/path/to/dir` or by typing a path at the interactive prompt.
- Non-interactive (CI / containers): set `SETUP_PROFILE=full|standard|guest|update`
  (and optionally `SETUP_FETCH=https|ssh|zip`), e.g.
  `curl -fsSL .../setup.sh | SETUP_PROFILE=standard bash`.
- Flags (highest precedence): the same selections work as flags, e.g.
  `./setup.sh --profile full --fetch ssh --yes`, or pick components directly with
  `link.sh` / `install.sh` toggles like `./setup.sh --zsh --git --pixi --uv`.
  Over `curl ... | bash`, pass them after `-s --`:
  `curl -fsSL .../setup.sh | bash -s -- --profile standard`.
  Run `./setup.sh --help` for the full list.
- The manual one-liners below remain available and produce the same result.

### Parallel execution and resume

`setup.sh`, `link.sh` and `install.sh` use up to four concurrent tasks by
default, capped by the detected CPU count. Set a positive limit with `-j N`,
`-jN`, `--jobs N` or `--jobs=N`. Use `-j 1` for serial execution.

```shell
./setup.sh --profile standard -j 3
./setup.sh --profile standard --fail-fast
./setup.sh --profile update --jobs=4
./link.sh --zsh --git --tmux -j2
./install.sh --pixi --pixi-pkgs --uv --python3 -j 1
```

The limit covers the whole run. Dependencies are ordered automatically when
selected together. Package managers can run concurrently, with one operation
per manager. Interactive and privileged steps run alone in the foreground.
Individual build tools may still use multiple threads.

The terminal shows a live progress table and prints each completed task's
output together. Set `NO_COLOR=1` or redirect output for plain logs.

By default, `setup.sh` continues after task failures, including during updates.
It reports all failed tasks and returns the first failure's exit code.
With `--fail-fast`, it stops scheduling new tasks on the first failure and
waits for running tasks to finish. Use `--fail-fast -j 1` to exit immediately
on a task failure. Standalone `link.sh` and `install.sh` always stop scheduling
on failure. Ctrl+C stops the workers.

Run the same command again to resume an interrupted install or update. You can
change `-j` between attempts. Completion markers under the XDG state directory
are keyed by checkout, selection and installer inputs. Cargo and uv also track
individual package installs. Links are checked again. A successful run clears
its markers so the next run checks for updates as usual.

An interrupted `update` can resume for 72 hours from its initial start.
Retries do not extend this window. At 72 hours or later, the next update
reruns all eligible tasks, including individual Cargo and uv packages.

### For me

<details>
<summary>Manual one-liners (same result as Quick start)</summary>

- Bootstrap Installation on local
  - Prerequisite: git, zsh (check by `git --version && zsh --version`)
    - macos: `xcode-select --install`
      - **DO NOT** launch zsh in other terminal until the installation is done
        (up to brew) because of OpenSSL issue
    - linux: `sudo apt install zsh git` or manually install by
      `install_scripts/`

```shell
mkdir -p ${HOME}/works && \
cd ${HOME}/works && \
git clone https://github.com/th2ch-g/dotfiles.git && \
cd ./dotfiles && \
./link.sh --zsh && \
./install.sh --pixi --pixi-pkgs --uv --cargo --cargo-pkgs --brew --brew-pkgs --warpd --claude-code --codex --agy --python3 --gh-ext --iterm2 --macos --dockutil --google-ime && \
./link.sh --git --tmux --vim --neovim --ssh --aerospace && \
git remote set-url origin git@github.com:th2ch-g/dotfiles.git && \
make setup
```

- Install on local via SSH
  - Supercomputers may limit parallel processes on login nodes. In that case, use
    `TOKIO_WORKER_THREADS=1 RAYON_NUM_THREADS=1 ./install.sh --python3 --pixi-pkgs`
    instead.

```shell
mkdir -p ${HOME}/works && \
cd ${HOME}/works && \
git clone git@github.com:th2ch-g/dotfiles.git && \
cd ./dotfiles && \
./link.sh --git --zsh --tmux --vim --neovim --ssh --aerospace && \
./install.sh --pixi --pixi-pkgs --uv --cargo --cargo-pkgs --claude-code --codex --agy --python3
```

- Install on local via HTTPS

```shell
mkdir -p ${HOME}/works && \
cd ${HOME}/works && \
git clone https://github.com/th2ch-g/dotfiles.git && \
cd ./dotfiles && \
./link.sh --git --zsh --tmux --vim --neovim --ssh --aerospace && \
./install.sh --pixi --pixi-pkgs --uv --cargo --cargo-pkgs --claude-code --codex --agy --python3
```

- Install without git

```shell
mkdir -p ${HOME}/works && \
wget https://github.com/th2ch-g/dotfiles/archive/refs/heads/main.zip && \
unzip main.zip && \
rm main.zip && \
mv dotfiles-main dotfiles && \
cd ./dotfiles && \
./link.sh --git --zsh --tmux --vim --neovim --ssh --aerospace && \
./install.sh --pixi --pixi-pkgs --uv --cargo --cargo-pkgs --claude-code --codex --agy --python3
```

</details>

### For Guest

<details>
<summary>Guest install (link-only)</summary>

```shell
git clone https://github.com/th2ch-g/dotfiles.git && \
cd ./dotfiles && \
./link.sh --zsh --vim --tmux --neovim
```

</details>

### From Dockerfile

<details>
<summary>Docker usage</summary>

#### Case1: Pull from ghcr

```shell
docker pull --platform linux/amd64 ghcr.io/th2ch-g/dotfiles:latest
docker run --platform linux/amd64 --rm -it ghcr.io/th2ch-g/dotfiles
```

Shortcut: `make docker-pull`

#### Case2: Build locally

```shell
git clone https://github.com/th2ch-g/dotfiles.git && \
cd ./dotfiles && \
docker image build -t myenv . && \
docker run --rm -it myenv
```

Shortcut: `make d`

</details>

## set-url for commit

```shell
make s
```

## Update

Choose **5) update** in `./setup.sh` to refresh an existing installation.
For non-interactive use, run either command from the dotfiles directory.

```shell
./setup.sh --profile update
SETUP_PROFILE=update ./setup.sh
```

Git checkouts run `git pull --ff-only` first. A failed pull stops the update.
Extracted ZIP directories use their current files. Use `make u` for a Git pull
alone.

- Existing links follow the checkout. Copies from `link.sh --cp` and the SSH
  config are updated when they match a known version in the local Git history.
  Other files require individual confirmation and are kept in non-interactive
  runs. New files and skills for Codex and Antigravity follow the detected
  installation method.
- Installed CLIs update independently of their package lists. For Cargo, uv,
  Pixi, Homebrew and GitHub CLI extensions, at least one active list entry
  must already be installed. A match selects the entire list, including
  missing entries. GitHub CLI also upgrades all installed extensions.
- **Sync can remove local packages without prompting.** [Pixi](pixi/README.md)
  prunes global environments outside its manifest. On macOS,
  [Homebrew](brew/README.md) removes packages outside the Brewfile.
- The update skips plugin setup, MCP registration and macOS defaults.
- Upgrading warpd requires sudo and a matching dotfiles receipt for an older
  version.
- Component flags cannot be combined with `update`. Setup reports failed tasks
  and continues with other updates unless you pass `--fail-fast`.

## Add release

```bash
make r
```

## Delete release (not recommended)

```bash
make delete-release TAG=vYYYY.MM.DD
```

## Development setup

Activate pre-commit hooks after cloning:

```bash
make setup
```

Run all linters/formatters manually:

```bash
make l
```

List all Makefile targets:

```bash
make help
```

See [AGENTS.md](AGENTS.md) for the full script/architecture reference
(also imported by `CLAUDE.md` for coding agents).
