# brew

Sync Homebrew to `Brewfile`: `brew bundle install --force-cleanup`
installs/upgrades listed packages and **uninstalls anything not in
`Brewfile`**. Invoked by `./install.sh --brew-pkgs` (Mac only).

`./setup.sh --profile update` skips this script. It runs `brew upgrade` only
for installed entries active in `Brewfile`. Commented entries stay installed.

```bash
./run.sh
```

`Brewfile` must stay sorted (enforced by the `sort-brewfile` pre-commit hook).
