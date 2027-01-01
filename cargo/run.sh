#!/bin/bash
# Update the Rust toolchain and install every cargo package listed in list.yaml.
#
# list.yaml holds a `packages:` sequence keyed by `crate:` or `url:`; optional
# `bin:` / `feature:` refine the install command:
#   - crate: <name>                 -> cargo binstall <name>
#   - crate: <name> + feature: <f>  -> cargo binstall <name> --features <f>
#   - url: <git-url>                -> cargo install --git <url>
#   - url: <git-url> + bin: <pkg>   -> cargo install --git <url> <pkg>
#   - url: <git-url> + feature: <f> -> cargo install --git <url> --features <f>
# `bin:` and `feature:` may be combined (feature takes a comma-separated list).
# `desc:` fields, the `packages:` header and `#` comment lines (disabled
# candidates) are ignored. This is a minimal yq-free YAML reader so the cargo
# bootstrap stays self-contained; keep list.yaml to the flat two-space-indent
# schema above or the parser will silently skip records.
#
# Failures are collected instead of aborting the loop: every package is
# attempted, and the script exits non-zero with a summary if any failed.

set -uo pipefail

source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

item_installed() {
    if [[ -z "${inventory+x}" ]]; then
        inventory=$(cargo install --list) || inventory=""
    fi
    awk -v spec="$1" -v pkg="$bin" '
        $2 ~ /^v[0-9]/ {
            sub(/^\(/, "", $3)
            sub(/#.*/, "", $3)
            sub(/\.git$/, "", $3)
            sub(/\.git$/, "", spec)
            if (($1 == spec && !$3) || ($3 == spec && (!pkg || $1 == pkg))) ok=1
        }
        END {exit !ok}' <<< "$inventory"
}

check_package() {
    local bin=$3
    if item_installed "${2:-$1}"; then exit 0; fi
}

if [[ "${1:-}" == --check-update ]]; then
    inventory=$(cargo install --list --offline) || exit 2
    each_cargo_package list.yaml check_package || exit 2
    exit 1
fi

rustup self update
rustup update

# Prefer the pixi-managed binary; bootstrap standalone Cargo installs.
if ! need_cmd cargo-binstall; then
    cargo install --locked cargo-binstall
fi

failed=()

install_package() {
    local crate=$1 url=$2 bin=$3 feature=$4
    # feature -> --features; expanded with the set-but-empty-safe idiom so an
    # absent feature adds no argument (and does not trip `set -u` on bash 3.2).
    local opts=()
    [[ -n "$feature" ]] && opts=(--features "$feature")
    if [[ -n "$url" ]]; then
        print_step "$url"
        if [[ -n "$bin" ]]; then
            install_item "$url" cargo install --locked --force --git "$url" "$bin" ${opts[@]+"${opts[@]}"} ||
                failed+=("$url $bin")
        else
            install_item "$url" cargo install --locked --force --git "$url" ${opts[@]+"${opts[@]}"} ||
                failed+=("$url")
        fi
    else
        print_step "$crate"
        install_item "$crate" cargo binstall -y --locked --force "$crate" ${opts[@]+"${opts[@]}"} ||
            failed+=("$crate")
    fi
}

each_cargo_package list.yaml install_package

if ((${#failed[@]} > 0)); then
    print_error "cargo-install-list: ${#failed[@]} package(s) failed:"
    printf '  - %s\n' "${failed[@]}" >&2
    exit 1
fi

print_info "cargo-install-list done"
