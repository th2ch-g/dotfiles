# brew

On macOS, `./install.sh --brew-pkgs` runs `brew/run.sh`. The `full` profile
selects it by default. The `update` profile selects the entire Brewfile when
at least one listed formula or cask is installed.

`brew bundle install --force-cleanup` installs or upgrades listed packages and
**removes unneeded packages without prompting**. Commenting out an entry makes
it eligible for removal unless another package still needs it.

```bash
./run.sh
```

`Brewfile` must stay sorted (enforced by the `sort-brewfile` pre-commit hook).
