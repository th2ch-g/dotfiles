#!/bin/bash
# Install every uv tool listed in requirements.txt (one tool per line).
#
# Each non-comment line is a uv tool spec: a PyPI name (optionally with
# extras, e.g. markitdown[all]) or a git+https URL. Blank lines and `#`
# comment lines are ignored.
#
# Failures are collected instead of aborting the loop: every tool is
# attempted, and the script exits non-zero with a summary if any failed.

set -uo pipefail

source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

failed=()

item_installed() {
    if [[ -z "${inventory+x}" ]]; then
        inventory=$(uv tool list --color never --show-version-specifiers) || inventory=""
    fi
    awk -v spec="$1" '
        function normalize(s) { gsub(/[-_.]+/, "-", s); return tolower(s) }
        BEGIN {sub(/\[.*/, "", spec)}
        $2 ~ /^v[0-9]/ {
            if ($0 !~ /git\+/ && normalize($1) == normalize(spec)) ok=1
            for (i=3; i<=NF; i++) if ($i == spec "]") ok=1
        }
        END {exit !ok}' <<< "$inventory"
}

if [[ "${1:-}" == --check-update ]]; then
    inventory=$(uv tool list --offline --color never --show-version-specifiers) || exit 2
fi

while IFS= read -r line; do
    # Skip comment lines and blank/whitespace-only lines.
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ -z "${line//[[:space:]]/}" ]] && continue

    # First whitespace-delimited token is the tool spec; ignore any trailing text.
    read -r target _ <<< "$line"
    if [[ "${1:-}" == --check-update ]]; then
        if item_installed "$target"; then exit 0; fi
        continue
    fi
    print_step "$target"

    install_item "$target" uv tool install -U "$target" || failed+=("$target")
done < requirements.txt || exit 2

if [[ "${1:-}" == --check-update ]]; then exit 1; fi

if ((${#failed[@]} > 0)); then
    print_error "python-install-list: ${#failed[@]} tool(s) failed:"
    printf '  - %s\n' "${failed[@]}" >&2
    exit 1
fi

print_info "python-install-list done"
