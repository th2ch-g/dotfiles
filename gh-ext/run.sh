#!/bin/bash
set -e

source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

if ! need_cmd gh; then
    print_error "gh is not installed (run: ./install.sh --pixi --pixi-pkgs)"
    exit 1
fi

if ! installed=$(gh extension list 2>&1); then
    if [[ "${1:-}" == --check-update && "$installed" == *"gh auth login"* &&
        ! -d "${XDG_DATA_HOME:-$HOME/.local/share}/gh/extensions" ]]; then
        exit 1
    fi
    print_error "$installed"
    exit 2
fi

while IFS= read -r line; do
    # Skip comments (header + disabled entries); read OWNER/REPO from "- repo:".
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" =~ ^[[:space:]]*-[[:space:]]+repo:[[:space:]]+([^[:space:]]+) ]] || continue
    ext="${BASH_REMATCH[1]}"
    if awk -v repo="$ext" '{for (i=1; i<=NF; i++) if ($i == repo) found=1} END {exit !found}' <<< "$installed"; then
        if [[ "${1:-}" == --check-update ]]; then exit 0; fi
        print_info "$ext already installed, skipping"
    elif [[ "${1:-}" != --check-update ]]; then
        print_step "$ext"
        gh extension install "$ext" < /dev/null || exit $?
    fi
done < list.yaml || exit 2

if [[ "${1:-}" == --check-update ]]; then exit 1; fi

# Upgrade all installed extensions to their latest release.
gh extension upgrade --all || true

print_info "gh-ext done"
