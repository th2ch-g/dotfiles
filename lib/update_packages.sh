# Serialize each manager without blocking independent package updates.
# shellcheck disable=SC2154
queue_package() {
    local manager=$1 name=$2 mode=$3 prev needs="$config_tasks cli:$1"
    shift 3
    case "$manager" in
        cargo | uv) needs+=" pkg:pixi:git" ;;
        gh) needs+=" pkg:pixi:gh" ;;
    esac
    for prev in "${task_ids[@]}"; do
        if [[ "$prev" == "pkg:$manager:"* ]]; then needs+=" $prev"; fi
    done
    task_add "pkg:$manager:$name" "$manager $name" "$needs" "$mode" "$@"
}

# Only queue packages present both locally and in the active manifests.
inspect_pixi() {
    local home=${PIXI_HOME:-$TOOLS/pixi} name
    local manifest="$home/manifests/pixi-global.toml"
    [[ -f "$manifest" ]] || return 0
    while read -r name; do
        [[ -f "$home/envs/$name/conda-meta/history" ]] || continue
        queue_package pixi "$name" normal env -u PIXI_FROZEN PIXI_HOME="$home" pixi global update "$name"
    done < <(awk -F '[][]' '
        /^\[envs\.[A-Za-z0-9_-]+\]/ {
            if (NR == FNR) active[$2] = 1
            else if ($2 in active) print substr($2,6)
        }' "$manifest" pixi/pixi-global.toml)
}

inspect_brew() {
    local formulas casks kind name flag mode
    formulas=$(brew list --formula --full-name) || {
        update_failed "brew list --formula"
        return
    }
    casks=$(brew list --cask) || {
        update_failed "brew list --cask"
        return
    }
    while read -r kind name; do
        case "$kind" in
            brew)
                flag=--formula mode=normal
                [[ $'\n'"$formulas"$'\n' == *$'\n'"$name"$'\n'* ]] || continue
                ;;
            cask)
                flag=--cask mode=terminal
                [[ $'\n'"$casks"$'\n' == *$'\n'"${name##*/}"$'\n'* ]] || continue
                ;;
        esac
        queue_package brew "$name" "$mode" env HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1 \
            HOMEBREW_NO_ASK=1 brew upgrade "$flag" "$name"
    done < <(awk -F '"' '/^(brew|cask) "/ {print $1 $2}' brew/Brewfile)
}

inspect_cargo_package() {
    local crate=$1 url=$2 bin=$3 feature=$4 previous_url=${5:-} name version source args
    while read -r name version source; do
        [[ "$version" == v* ]] || continue
        args=(install --locked)
        if [[ -n "$url" ]]; then
            source=${source#(}
            source=${source%%#*}
            [[ -z "$bin" || "$name" == "$bin" ]] || continue
            [[ "${source%.git}" == "${url%.git}" ||
                (-n "$previous_url" && "${source%.git}" == "${previous_url%.git}") ]] || continue
            args+=(--git "$url")
        else
            [[ -z "$source" && "$name" == "$crate" ]] || continue
        fi
        [[ -z "$feature" ]] || args+=(--features "$feature")
        queue_package cargo "$name" normal cargo "${args[@]}" "$name"
    done <<< "$installed_crates"
}

inspect_uv() {
    local installed name
    installed=$(uv tool list --color never --show-version-specifiers) || {
        update_failed "uv tool list"
        return
    }
    while read -r name; do
        queue_package uv "$name" normal uv tool upgrade "$name"
    done < <(awk '
        function normalize(s) { gsub(/[-_.]+/, "-", s); return tolower(s) }
        FNR == NR {
            if (NF && $1 !~ /^#/) {
                sub(/\[.*/, "", $1)
                if ($1 ~ /^git\+/) urls[$1] = 1
                else tools[normalize($1)] = 1
            }
            next
        }
        $2 ~ /^v[0-9]/ {
            if ($0 ~ /git\+/) {
                for (i = 3; i <= NF; i++) {
                    sub(/\]$/, "", $i)
                    if ($i in urls) print $1
                }
            } else if (normalize($1) in tools) print $1
        }' python3/requirements.txt - <<< "$installed")
}

inspect_gh() {
    local installed repo
    installed=$(gh extension list) || {
        update_failed "gh extension list"
        return
    }
    while read -r repo; do
        if awk -v repo="$repo" '{for(i=1;i<=NF;i++) if ($i == repo) found=1} END{exit !found}' <<< "$installed"; then
            queue_package gh "$repo" normal gh extension upgrade "${repo##*/}"
        fi
    done < <(awk '$1 == "-" && $2 == "repo:" {print $3}' gh-ext/list.yaml)
}

inspect_packages() {
    local installed_crates
    if need_cmd pixi; then inspect_pixi; fi
    if [[ "$OS" == Mac ]] && need_cmd brew; then inspect_brew; fi
    if need_cmd cargo; then
        if installed_crates=$(cargo install --list); then
            each_cargo_package cargo/list.yaml inspect_cargo_package
        else
            update_failed "cargo install --list"
        fi
    fi
    if need_cmd uv; then inspect_uv; fi
    if need_cmd gh; then inspect_gh; fi
}
