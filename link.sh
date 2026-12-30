#!/bin/bash
set -e

# cwd check
if [ ! -e "$PWD/link.sh" ]; then
    echo "link.sh is not detected"
    echo "execute ./link.sh in dotfiles directory"
    exit 1
fi

DOTFILES_DIR=$PWD
source "$DOTFILES_DIR/lib/utils.sh"

USAGE='
link.sh:
    dotfiles linker / copier / unlinker

USAGE:
    ./link.sh [FLAGS]

EXAMPLE:
    ./link.sh                            only OS check
    ./link.sh --vim --zsh --tmux --git   dotfiles link
    ./link.sh --unlink                   all dotfiles unlink

OPTIONS:
    -h, --help              print help
    -j, --jobs N            concurrent tasks (default: up to 4, 1 for serial)
    -u, --unlink            all dotfiles unlink
        --vim               vim dotfiles link
        --zsh               zsh dotfiles link
        --tmux              tmux dotfiles link
        --git               git dotfiles link
        --alacritty         alacritty dotfiles link
        --neovim            neovim dotfiles link
        --yabai             yabai dotfiles link
        --skhd              skhd dotfiles link
        --aerospace         aerospace dotfiles link
        --codex             link codex profile, instructions and skills
        --agy               link Antigravity CLI settings and instructions
        --claude            claude dotfiles link
        --ssh               ssh config file copy
        --bash              bash profile link (not recommend)
        --cp                use cp instead of ln
        --rm                use rm instead of unlink
'

source "$DOTFILES_DIR/lib/links.sh"

# mode flags
unlink_flag=false
cp_flag=false
rm_flag=false

# enabled tools (populated by option parser)
tools=()
JOBS=""

has_tool() {
    local t
    for t in "${tools[@]}"; do
        [[ "$t" == "$1" ]] && return 0
    done
    return 1
}

create_link() {
    local src=$1
    local dest=$2
    if $cp_flag; then
        if [ -d "$src" ]; then
            # cp -R <dir> <existing-dir> would nest <dir> inside it on re-runs;
            # copy the directory contents instead so re-runs merge in place.
            mkdir -p "$dest"
            cp -R "$src/." "$dest/"
        else
            cp "$src" "$dest"
        fi
        print_info "Copied $(basename "$dest")"
    else
        if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
            print_info "$(basename "$dest") is already linked, skipping"
        elif [ -d "$dest" ] && [ ! -L "$dest" ]; then
            # ln -n only guards symlink dests: with a real directory it would
            # silently create the link *inside* it (e.g. ~/.config/zsh/zsh)
            print_warn "$(basename "$dest") exists as a real directory, not replacing"
        elif ln -nsi "$src" "$dest"; then
            print_info "Linked $(basename "$dest")"
        else
            # ln -i answers "no" on a non-tty stdin and exits 1, which would
            # abort the whole run under `set -e`; treat it as a skip instead.
            print_warn "$(basename "$dest") exists and was not replaced, skipping"
        fi
    fi
}
remove_link() {
    local target=$1
    if $rm_flag; then
        rm -ir "$target" && print_info "Removed $(basename "$target")"
    else
        if [ -L "$target" ]; then
            unlink "$target" && print_info "Unlinked $(basename "$target")"
        fi
    fi
}
remove_managed_link() {
    local src=$1 dest=$2
    if [[ -L "$dest" && "$(readlink "$dest")" == "$src" ]] ||
        { $rm_flag && [[ -e "$dest" && ! -L "$dest" && ! "$dest" -ef "$src" ]] && diff -qr "$src" "$dest" > /dev/null; }; then
        remove_link "$dest"
    fi
}
link_agent_file() {
    local src=$1 dest=$2
    if $cp_flag && [[ -L "$dest" || (-d "$dest" && ! -d "$src") ]]; then
        print_warn "Skipping copy to incompatible destination: $dest"
    else
        create_link "$src" "$dest"
    fi
}
do_link() {
    local name=$1
    print_info "$name link start"
    each_target "$name" create_link
    print_info "$name link done"
}

# option parser
while :; do
    case $1 in
        -h | --help)
            echo "$USAGE" >&1
            exit 0
            ;;
        -j | --jobs)
            set_jobs "${2:-}"
            shift
            ;;
        -j*) set_jobs "${1#-j}" ;;
        --jobs=*) set_jobs "${1#*=}" ;;
        -u | --unlink)
            unlink_flag=true
            ;;
        --vim) tools+=(vim) ;;
        --zsh) tools+=(zsh) ;;
        --tmux) tools+=(tmux) ;;
        --git) tools+=(git) ;;
        --alacritty) tools+=(alacritty) ;;
        --neovim) tools+=(neovim) ;;
        --ssh) tools+=(ssh) ;;
        --bash) tools+=(bash) ;;
        --cp) cp_flag=true ;;
        --rm) rm_flag=true ;;
        --yabai) tools+=(yabai) ;;
        --skhd) tools+=(skhd) ;;
        --aerospace) tools+=(aerospace) ;;
        --codex) tools+=(codex) ;;
        --agy) tools+=(agy) ;;
        --claude) tools+=(claude) ;;
        --)
            shift
            break
            ;;
        -?*)
            print_error "Unknown option: $1"
            exit 1
            ;;
        *)
            break
            ;;
    esac
    shift
done

detect_os
if [[ -z "${DOTFILES_WORKER:-}" ]]; then
    print_info "detected $OS ($(uname -m))"
fi

if [ ! -d "$XDG_CONFIG_HOME" ]; then
    mkdir -p "$XDG_CONFIG_HOME"
fi

if $unlink_flag || $rm_flag; then
    print_info "Start unlink dotfiles"
    set +e
    print_warn "Ignore error"

    # $HOME/dotfiles
    for dotfile in .bash_profile .claude; do
        remove_link $HOME/$dotfile
    done
    if [[ ! "$codex_home" -ef "$PWD/codex" ]]; then
        each_target codex remove_managed_link
    fi
    each_target agy remove_managed_link

    # $XDG_CONFIG_HOME/dotfiles
    for target in git zsh sheldon tmux alacritty vim nvim yabai skhd aerospace; do
        remove_link ${XDG_CONFIG_HOME}/$target
    done
    remove_link ${HOME}/.zshenv

    print_info "dotfiles unlink done"
    set -e
fi

if [[ -z "${DOTFILES_WORKER:-}" ]]; then
    source ./lib/tasks.sh
    LINK_TOOLS=()
    INSTALL_FLAGS=()
    for tool in "${tools[@]}"; do LINK_TOOLS+=("--$tool"); done
    queue_components
    run_tasks LINK
    exit 0
fi
worker=$DOTFILES_WORKER
unset DOTFILES_WORKER

# vim link
if has_tool vim; then
    do_link vim
    if command -v vim > /dev/null 2>&1; then
        set +e
        export VIM_AI=1
        vim -e -c "JetpackSync" -c "qa"
        set -e
    fi
fi

# zsh link
if has_tool zsh; then
    do_link zsh
    if [[ ! -f $XDG_CONFIG_HOME/zsh/.zshrc_local ]]; then
        touch "$XDG_CONFIG_HOME/zsh/.zshrc_local"
    fi
    if [[ ! -f $XDG_CONFIG_HOME/zsh/.zshenv_local ]]; then
        touch "$XDG_CONFIG_HOME/zsh/.zshenv_local"
    fi
fi

# tmux link
if has_tool tmux; then
    do_link tmux
fi

# git link
if has_tool git; then
    do_link git
fi

# alacritty link
if has_tool alacritty; then
    do_link alacritty
fi

# neovim link
if has_tool neovim; then
    do_link neovim
    if command -v nvim > /dev/null 2>&1; then
        export VIM_AI=1
        set +e
        nvim --headless "+Lazy! update" +qa
        set -e
    fi
fi

# ssh config file copy
copy_ssh() {
    local src=$1 dest=$2
    print_info "ssh config file copy start"
    mkdir -p "${dest%/*}"
    if [[ ! -e "$dest" && ! -L "$dest" ]]; then
        cp "$src" "$dest"
        print_info "ssh config file copy done"
    else
        print_warn "$dest already exists"
    fi
}
if has_tool ssh; then
    each_target ssh copy_ssh
fi

# bash link
if has_tool bash; then
    do_link bash
fi

# yabai
if has_tool yabai && [[ $OS == "Mac" ]]; then
    do_link yabai
    if command -v yabai > /dev/null 2>&1; then
        # --start-service fails when the service is already loaded (aborting
        # under `set -e`), so restart first and fall back to a fresh start.
        yabai --restart-service 2> /dev/null || yabai --start-service
    fi
fi

# skhd
if has_tool skhd && [[ $OS == "Mac" ]]; then
    do_link skhd
    if command -v skhd > /dev/null 2>&1; then
        # same as yabai: restart if loaded, otherwise start fresh
        skhd --restart-service 2> /dev/null || skhd --start-service
    fi
fi

# aerospace
if has_tool aerospace && [[ $OS == "Mac" ]]; then
    do_link aerospace
fi

# Codex writes trust to the active profile. Only link its read-only input.
if has_tool codex; then
    print_info "codex link start"
    if [[ "$codex_home/config.toml" -ef "$PWD/codex/config.toml" || -L "$codex_home/dotfiles.config.toml" ]]; then
        print_error "Keep the Codex user config and runtime profile outside the repository"
        exit 1
    fi
    mkdir -p "$codex_home/skills"
    each_target codex link_agent_file
    print_info "codex link done"
fi

link_agy_file() {
    if [[ "$2" == "$agy_settings" ]]; then
        link_agent_file "$1" "$2"
        return
    fi
    if [[ -L "$agy_instructions" && "$(readlink "$agy_instructions")" == "$PWD/codex/AGENTS.md" ]]; then
        unlink "$agy_instructions"
    fi
    if [[ -e "$agy_instructions" || -L "$agy_instructions" ]]; then
        print_info "Keeping existing Antigravity instructions"
    else
        create_link "$1" "$2"
    fi
}
if has_tool agy; then
    if [[ "$HOME/.gemini/antigravity-cli/settings.json" -ef "$PWD/agy/settings.json" ]]; then
        print_error "Keep Antigravity CLI runtime settings outside the repository"
        exit 1
    fi
    mkdir -p "${agy_settings%/*}" "${agy_instructions%/*}"
    each_target agy link_agy_file
fi

# claude
if has_tool claude; then
    if [[ "$worker" != claude-setup ]]; then
        do_link claude
    elif command -v claude > /dev/null 2>&1; then
        set +e
        claude mcp add -s user -t http deepwiki https://mcp.deepwiki.com/mcp

        claude mcp add -s user --transport stdio codex -- codex mcp-server

        # claude mcp add serena \
        #     --scope user \
        #     -- uvx \
        #     --from git+https://github.com/oraios/serena \
        #     serena-mcp-server \
        #     --context claude-code \
        #     --project . \
        #     --enable-web-dashboard false

        # claude mcp add playwright npx @playwright/mcp@latest

        # essential skills
        # claude plugin marketplace add anthropics/skills
        # claude plugin install document-skills@anthropic-agent-skills
        # claude plugin install example-skills@anthropic-agent-skills

        # financial skill
        # claude plugin marketplace add anthropics/financial-services-plugins
        # claude plugin install financial-analysis@financial-services-plugins
        # claude plugin install investment-banking@financial-services-plugins
        # claude plugin install equity-research@financial-services-plugins
        # claude plugin install private-equity@financial-services-plugins
        # claude plugin install wealth-management@financial-services-plugins

        # official plugins
        # claude plugin marketplace add anthropics/claude-plugins-official
        # claude plugin install agent-sdk-dev@claude-plugins-official
        # claude plugin install asana@claude-plugins-official
        # claude plugin install atlassian@claude-plugins-official
        # claude plugin install clangd-lsp@claude-plugins-official
        # claude plugin install claude-code-setup@claude-plugins-official
        # claude plugin install claude-md-management@claude-plugins-official
        # claude plugin install code-review@claude-plugins-official
        # claude plugin install code-simplifier@claude-plugins-official
        # claude plugin install commit-commands@claude-plugins-official
        # claude plugin install csharp-lsp@claude-plugins-official
        # claude plugin install explanatory-output-style@claude-plugins-official
        # claude plugin install feature-dev@claude-plugins-official
        # claude plugin install figma@claude-plugins-official
        # claude plugin install firebase@claude-plugins-official
        # claude plugin install frontend-design@claude-plugins-official
        # claude plugin install github@claude-plugins-official
        # claude plugin install gitlab@claude-plugins-official
        # claude plugin install gopls-lsp@claude-plugins-official
        # claude plugin install greptile@claude-plugins-official
        # claude plugin install hookify@claude-plugins-official
        # claude plugin install jdtls-lsp@claude-plugins-official
        # claude plugin install kotlin-lsp@claude-plugins-official
        # claude plugin install learning-output-style@claude-plugins-official
        # claude plugin install linear@claude-plugins-official
        # claude plugin install lua-lsp@claude-plugins-official
        # claude plugin install php-lsp@claude-plugins-official
        # claude plugin install pinecone@claude-plugins-official
        # claude plugin install playground@claude-plugins-official
        # claude plugin install plugin-dev@claude-plugins-official
        # claude plugin install pr-review-toolkit@claude-plugins-official
        # claude plugin install pyright-lsp@claude-plugins-official
        # claude plugin install ralph-loop@claude-plugins-official
        # claude plugin install rust-analyzer-lsp@claude-plugins-official
        # claude plugin install security-guidance@claude-plugins-official
        # claude plugin install serena@claude-plugins-official
        # claude plugin install skill-creator@claude-plugins-official
        # claude plugin install slack@claude-plugins-official
        # claude plugin install stripe@claude-plugins-official
        # claude plugin install supabase@claude-plugins-official
        # claude plugin install swift-lsp@claude-plugins-official
        # claude plugin install typescript-lsp@claude-plugins-official
        # claude plugin install vercel@claude-plugins-official
        #
        # claude plugin marketplace add anthropics/claude-for-legal
        # for p in commercial-legal corporate-legal privacy-legal product-legal employment-legal ai-governance-legal regulatory-legal ip-legal litigation-legal legal-clinic law-student legal-builder-hub cocounsel-legal; do
        #     claude plugin install "$p@claude-for-legal"
        # done
        #
        # claude plugin marketplace add anthropics/knowledge-work-plugins
        # for p in productivity sales customer-support product-management marketing legal finance data enterprise-search bio-research cowork-plugin-management; do
        #     claude plugin install "$p@knowledge-work-plugins"
        # done
        #
        # claude plugin marketplace add anthropics/claude-plugins-community
        # claude plugin install eli5@claude-community
        #
        # claude plugin marketplace add cursor/plugins
        # for p in pstack origin-apps; do
        #     claude plugin install "$p@cursor-plugins"
        # done
        #
        # claude plugin marketplace add google/skills
        #
        # claude plugin marketplace add t-0hmura/reaction-draw
        # claude plugin install reaction-draw@t-0hmura

        if command -v npx > /dev/null 2>&1; then
            (cd "${HOME}" && DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 npx -y skills add google-deepmind/science-skills -g -a claude-code -s '*' -y)
        fi
        set -e
    fi
fi
