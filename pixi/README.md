# pixi

Global CLI tools managed declaratively via `pixi-global.toml`.

`run.sh` links the manifest into `$PIXI_HOME/manifests/` and runs
`pixi global sync`. The `update` profile selects the entire manifest when at
least one listed environment is installed.

```bash
./run.sh
```

Rust CLIs with conda-forge builds for macOS (Intel and Apple Silicon) and
Linux x86-64 use this manifest. Their original Cargo entries remain commented out
in `cargo/list.yaml` as fallbacks. Packages missing those builds, including
`nviwatch` and `silicon`, remain active in Cargo. A matching package name
alone is not enough: conda-forge's `pastel` and `r-matrix` are unrelated tools.

The zsh configuration puts pixi before Cargo on `PATH`, so previously installed
Cargo copies do not shadow migrated commands. Start a new shell after syncing.

## Gotchas

`run.sh` ends in `pixi global sync`, which prunes every environment under
`$PIXI_HOME/envs/` that this manifest does not declare. Anything installed by
hand into that directory is deleted on the next run. Tools that do not come
from conda-forge belong in `$TOOLS/<name>` instead -- `$TOOLS/ollama` was
installed from the upstream release tarball for that reason.

Keep platform-specific build pins out of this shared manifest.
`pixi global` uses `--platform` to select the installation target and has
no per-platform dependency table.
