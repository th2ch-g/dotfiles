# dotfiles

![last-commit](https://img.shields.io/github/last-commit/th2ch-g/dotfiles)
![license](https://img.shields.io/github/license/th2ch-g/dotfiles)
![repo-size](https://img.shields.io/github/repo-size/th2ch-g/dotfiles)

<!-- TOC GFM -->

- [Install](#install)
  - [Quick start (interactive)](#quick-start-interactive)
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

Bootstrap with a single `curl ... | bash` command (rustup-style). It prompts for
how to fetch the repo, an install profile, and optional developer setup, then
delegates to `link.sh` / `install.sh`:

```shell
curl -fsSL https://raw.githubusercontent.com/th2ch-g/dotfiles/main/setup.sh | bash
```

- Fetch method: `HTTPS clone`, `SSH clone`, or `ZIP download` (no git history —
  the "without git" path).
- Profiles: `full` (everything for this machine), `standard` (core tools),
  `guest` (link-only), or `customize` (toggle each component).
- Prerequisites: missing `git` / `zsh` / `unzip` can be installed on the spot
  after a confirmation prompt (Linux: apt/dnf/pacman/zypper/apk via sudo;
  macOS: `xcode-select --install`).
- Developer setup (git checkouts only): optionally switch `origin` to SSH and
  run `make setup` (pre-commit hooks).
- Install location: defaults to `~/works/dotfiles`; override with
  `SETUP_DIR=/path/to/dir` or by typing a path at the interactive prompt.
- Non-interactive (CI / containers): set `SETUP_PROFILE=full|standard|guest`
  (and optionally `SETUP_FETCH=https|ssh|zip`), e.g.
  `curl -fsSL .../setup.sh | SETUP_PROFILE=standard bash`.
- Flags (highest precedence): the same selections work as flags, e.g.
  `./setup.sh --profile full --fetch ssh --yes`, or pick components directly with
  `link.sh` / `install.sh` toggles like `./setup.sh --zsh --git --pixi --uv`.
  Over `curl ... | bash`, pass them after `-s --`:
  `curl -fsSL .../setup.sh | bash -s -- --profile standard`.
  Run `./setup.sh --help` for the full list.
- The manual one-liners below remain available and produce the same result.

From an existing checkout, run the following commands to install or update
[Google Antigravity CLI](https://antigravity.google/docs/getting-started/?tab=cli)
and enable the recommended settings.

```shell
./install.sh --agy && ./link.sh --agy
```

Open a new shell with the dotfiles Zsh configuration and run `agy` to sign in.
The `full` and `standard` profiles install the CLI. Linking is optional.
Zsh passes [agy/settings.json](agy/settings.json) via `--settings` for full-screen
dark mode, usage indicators, notifications, and sandboxed commands where supported.
The link step also shares Codex's Japanese response instructions with Antigravity
if it has no existing `~/.gemini/config/AGENTS.md`. Workspace trust stays local.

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
./install.sh --pixi --pixi-pkgs --uv --cargo --cargo-pkgs --brew --brew-pkgs --warpd --claude-code --codex --agy --llama-cpp --python3 --gh-ext --iterm2 --macos && \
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

```shell
make u
```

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

Claude Code integration (project-scoped `.claude/`): a PostToolUse hook
in `.claude/settings.json` runs pre-commit on every file the agent
edits so lint feedback is immediate, and the `/new-installer <tool>`
skill scaffolds a new `install_scripts/` installer end-to-end.

See [AGENTS.md](AGENTS.md) for the full script/architecture reference
(also imported by `CLAUDE.md` for coding agents).
