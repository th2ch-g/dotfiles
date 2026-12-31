# macOS

Apply macOS `defaults` (Dock, keyboard, trackpad, screenshots, sound, etc.).
The `--dockutil` flag additionally rebuilds the Dock via `dockutil`; install
it first (`brew "dockutil"`) and keep Homebrew on `PATH`.

```bash
export PATH="/opt/homebrew/bin:$PATH"
./run.sh --dockutil
```

Both `./setup.sh --macos` and `./install.sh --macos` pass `--dockutil --google-ime`
to this script. The macOS `full` profile includes this step.

## Google Japanese Input

`brew/Brewfile` installs Google Japanese Input. When both flags are selected,
`--google-ime` waits for `--brew-pkgs`. To enable and select Hiragana (Google)
on its own without changing the Dock or other macOS settings, run either
command from the repository root:

```bash
./setup.sh --google-ime -y
./install.sh --google-ime
```

The first run uses System Settings in a logged-in desktop session. It requires
Swift and Accessibility access for the invoking app. The helper recognizes
Japanese and English controls and checks that only Hiragana (Google) is
selected before adding it. If automation is unavailable, add it manually in
System Settings > Keyboard > Input Sources > Edit.

Once enabled, the helper uses the Text Input Sources API to select and verify
Hiragana without opening System Settings. Existing input sources are preserved.

`./macos/run.sh --google-ime` also applies the other macOS defaults. IME failures
warn and allow setup to continue. If a fresh install is unavailable, restart
the Mac and retry `./install.sh --google-ime`.
