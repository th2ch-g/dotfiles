#!/bin/bash
set -e
set -o pipefail

# for macos
source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

VERSION=1.3.5
receipt="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/warpd"
sudo_args=()
if [[ "${DOTFILES_UPDATE_ONLY:-}" == 1 && $# == 0 ]]; then set -- --update-only; fi
if [[ "${1:-}" == --check-update || "${1:-}" == --update-only ]]; then
    need_cmd warpd || exit 1
    [[ -f "$receipt" && "$(cksum "$(command -v warpd)")" == "$(< "$receipt")" ]] || exit 1
    [[ "$(warpd --version)" =~ ^warpd[[:space:]]v([0-9.]+) ]] || exit 1
    older_version "${BASH_REMATCH[1]}" "$VERSION" || exit 1
    [[ "$1" != --check-update ]] || exit 0
    [[ "${NONINTERACTIVE:-0}" == 0 ]] || sudo_args=(-n)
else
    skip_if_installed warpd
fi

curl -fL "https://github.com/rvaiya/warpd/releases/download/v${VERSION}/warpd-${VERSION}-osx.tar.gz" |
    sudo "${sudo_args[@]}" tar xzvfC - /
if [[ "${1:-}" == --update-only ]]; then
    launchctl kickstart -k "gui/$(id -u)/com.warpd.warpd" || launchctl load /Library/LaunchAgents/com.warpd.warpd.plist
else
    launchctl load /Library/LaunchAgents/com.warpd.warpd.plist
fi
mkdir -p "${receipt%/*}"
cksum "$(command -v warpd)" > "$receipt"

print_info "warpd install done"
