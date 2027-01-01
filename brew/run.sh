#!/bin/bash
set -e

source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

if ! command -v brew > /dev/null 2>&1; then
    print_error "brew is not installed"
    exit 1
fi

if [[ "${1:-}" == --check-update ]]; then
    formulas=$(brew list --formula --full-name) || exit 2
    casks=$(brew list --cask --full-name) || exit 2
    {
        printf '%s\n' "$formulas" | sed 's/^/brew /'
        printf '%s\n' "$casks" | sed 's/^/cask /'
    } | awk '
        FILENAME == "Brewfile" {
            if ($1 == "brew" || $1 == "cask") {
                gsub(/[",]/, "", $2)
                listed[$1, tolower($2)] = 1
            }
            next
        }
        ($1, tolower($2)) in listed {found=1}
        END {exit !found}' Brewfile -
    exit 0
fi

# Sync the system to the Brewfile: install/upgrade listed packages and
# uninstall anything not listed without prompting.
brew bundle install --force-cleanup
# yabai --start-service
# skhd --start-service
# yabai --restart-service
# skhd --restart-service

print_info "done"
