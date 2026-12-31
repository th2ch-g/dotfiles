# macOS

Choose any combination of these flags in `macos/run.sh`, `install.sh`, or
`setup.sh`. Running `macos/run.sh` without flags prints help.

- `--macos` applies system settings, including Dock position and auto-hide,
  keyboard, trackpad, screenshots, and sound. Some commands require sudo.
- `--dockutil` **removes all Dock items** and adds the configured apps and
  folders. It requires `dockutil` on `PATH`.
- `--google-ime` enables and selects Hiragana (Google).

The macOS `full` profile selects all three. The `customize` profile prompts
for each separately and recommends Google Japanese Input.

```bash
./macos/run.sh --macos
./macos/run.sh --macos --google-ime
./macos/run.sh --macos --dockutil --google-ime
```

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

IME failures warn and allow setup to continue. If a fresh install is
unavailable, restart the Mac and retry `./install.sh --google-ime`.
