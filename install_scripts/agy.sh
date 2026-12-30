#!/bin/bash
set -eo pipefail

source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

export PATH="$PATH:$HOME/.local/bin"
update_if_installed agy agy update

if [[ $(uname -s) == Linux && $(ldd --version 2>&1) == *musl* ]]; then
    print_warn "Antigravity CLI requires glibc on Linux, skipping"
    exit 0
fi

curl -fsSL https://antigravity.google/cli/install.sh | bash
"$HOME/.local/bin/agy" --version

print_info "agy install done"
