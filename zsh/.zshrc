#=================================================
local DEBUG=0
if [ $DEBUG -eq 1 ]; then
    zmodload zsh/zprof && zprof
fi

# export
export LS_COLORS='di=38;2;171;144;121' # ls color -> light brown
export WORDCHARS='*?_-.[]~=&;!#$%^(){}<>'
export GPG_TTY=$TTY
export HISTFILE="${ZDOTDIR:-$HOME/.config/zsh}/history"
export LESS='-g -i -M -Q -R -S -w -X -z-4 --no-vbell'
if [[ -z "$LESSOPEN" ]] && (( $#commands[(i)lesspipe(|.sh)] )); then
  export LESSOPEN="| /usr/bin/env $commands[(i)lesspipe(|.sh)] %s 2>&-"
fi
export SAVEHIST=100000000
export HISTSIZE=100000
export CLICOLOR=1

# log helpers (mirror lib/utils.sh: ✔ green / ⚠ yellow / ✖ red).
# Gate on TTY + NO_COLOR so piped / NO_COLOR output stays plain.
print_info() {
    if [[ -z ${NO_COLOR:-} && -t 1 ]]; then print -- "\033[32m✔ $1\033[0m"; else print -r -- "✔ $1"; fi
}
print_warn() {
    if [[ -z ${NO_COLOR:-} && -t 2 ]]; then print -u2 -- "\033[33m⚠ $1\033[0m"; else print -u2 -r -- "⚠ $1"; fi
}
print_error() {
    if [[ -z ${NO_COLOR:-} && -t 2 ]]; then print -u2 -- "\033[31m✖ $1\033[0m"; else print -u2 -r -- "✖ $1"; fi
}

# override source
function source {
  ensure_zcompiled $1
  builtin source "$@"
}
function ensure_zcompiled {
  local compiled="$1.zwc"
  if [[ ! -r "$compiled" || "$1" -nt "$compiled" ]]; then
    echo "\033[1;36mCompiling\033[m $1"
    zcompile $1
  fi
}
ensure_zcompiled ${ZDOTDIR:-$HOME/.config/zsh}/.zshrc

# additional settings
# sheldon
local USE_PLUGINS=1
if [[ $USE_PLUGINS -eq 1 ]]; then
    if ! command -v sheldon &> /dev/null; then
        curl --proto '=https' -fLsS https://rossmacarthur.github.io/install/crate.sh \
            | bash -s -- --repo rossmacarthur/sheldon --to ${HOME}/.local/bin
    fi
    # eval "$(sheldon source)"
    SHELDON_CACHE="${ZDOTDIR:-$HOME/.config/zsh}/sheldon_cache.zsh"
    SHELDON_TOML="${XDG_CONFIG_HOME:-$HOME/.config}/sheldon/plugins.toml"
    if [[ ! -r "$SHELDON_CACHE" || "$SHELDON_TOML" -nt "$SHELDON_CACHE" ]]; then
        sheldon source > $SHELDON_CACHE
    fi
    source $SHELDON_CACHE
fi
if (( $+functions[zsh-defer] )); then
    DEFER="zsh-defer"
else
    DEFER=""
fi

# eza
if (( $+commands[eza] )); then
    alias ls="eza --color=auto"
else
    alias ls="ls --color=auto"
fi

# zoxide
if (( $+commands[zoxide] )); then
    # eval "$(zoxide init zsh)"
    ZOXIDE_CACHE="${ZDOTDIR:-$HOME/.config/zsh}/zoxide_cache.zsh"
    if [[ ! -r "$ZOXIDE_CACHE" || "$(command -v zoxide)" -nt "$ZOXIDE_CACHE" ]]; then
        zoxide init zsh > $ZOXIDE_CACHE
    fi
    $DEFER source $ZOXIDE_CACHE
fi

# prompt
if [ $USE_PLUGINS -eq 1 ]; then
    autoload -Uz promptinit && promptinit
    prompt pure
    zstyle :prompt:pure:user color green
    zstyle :prompt:pure:host color green
    $DEFER autoload -Uz colors
    $DEFER colors
else
    # define prompt like pure
    autoload -Uz vcs_info
    zstyle ':vcs_info:*' enable git
    precmd() {
        vcs_info
    }
    zstyle ':vcs_info:git:*' formats       ' %F{cyan}%b%f'
    zstyle ':vcs_info:git:*' actionformats ' %F{cyan}%b%f (%a)'
    zstyle ':vcs_info:git:*' check-for-changes true
    zstyle ':vcs_info:git:*' unstagedstr ' %F{yellow}* M%f'
    zstyle ':vcs_info:git:*' stagedstr ' %F{green}* A%f'
    setopt PROMPT_SUBST
    REPORTTIME=3
    preexec() {
      (( ${TMOUT:-0} > 0 )) && { TMOUT=$TMOUT; }
      timer=${timer:-$SECONDS}
    }
    precmd_exec_time() {
      if [ $timer ]; then
        now=$SECONDS
        delta=$((now - timer))

        if [ $delta -gt $REPORTTIME ]; then
          RPROMPT="%F{yellow}${delta}s%f"
        else
          RPROMPT=""
        fi
        unset timer
      fi
    }
    precmd_functions+=(precmd_exec_time)
    PROMPT='%F{blue}%~%f${vcs_info_msg_0_}
%(?.%F{blue}.%F{red})❯%f '
fi

# basic
setopt auto_cd
setopt auto_pushd
# setopt correct
setopt ignore_eof
setopt no_beep
setopt pushd_ignore_dups
bindkey -e
bindkey '^[[1;5D' backward-word
bindkey '^[[1;5C' forward-word
bindkey '^[[5D' backward-word
bindkey '^[[5C' forward-word
bindkey '^[[1;6D' backward-word
bindkey '^[[1;6C' forward-word
bindkey '^[[6D' backward-word
bindkey '^[[6C' forward-word
bindkey '^[b' backward-word
bindkey '^[f' forward-word

# history
setopt extended_history
setopt hist_ignore_all_dups
setopt hist_ignore_space
setopt hist_reduce_blanks
setopt hist_save_no_dups
setopt share_history

# autoload -Uz history-search-end
# zle -N history-beginning-search-backward-end history-search-end
# zle -N history-beginning-search-forward-end history-search-end
# bindkey "^P" history-beginning-search-backward-end
# bindkey "^N" history-beginning-search-forward-end

# compinit
autoload -Uz compinit
# Keep shared-home caches separate across hosts, platforms, and zsh builds.
typeset -g ZSH_COMPDUMP="${ZDOTDIR:-$HOME/.config/zsh}/.zcompdump-${HOST:-unknown}-${OSTYPE:-unknown}-${VENDOR:-unknown}-${ZSH_VERSION}"
# Ignore insecure completion paths instead of blocking a remote login prompt.
if [[ -n ${ZSH_COMPDUMP}(#qN.mh+24) ]]; then
    $DEFER compinit -i -d "$ZSH_COMPDUMP"
else
    $DEFER compinit -i -C -d "$ZSH_COMPDUMP"
fi
# Register zoxide tab completion after compinit (compdef is unavailable before compinit)
(( $+commands[zoxide] )) && $DEFER compdef __zoxide_z_complete z
setopt auto_param_keys
setopt auto_param_slash
setopt complete_in_word
zstyle ':completion:*:default' menu select=2
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"

# alias
# mkdir alias
alias mkdir="mkdir -p"
alias mkdird='mkdir -p $(date +%Y.%-m.%-d)'

# cd alias
alias .....="cd ../../../../"
alias ....="cd ../../../"
alias ...="cd ../../"
alias cdb="cd $BIN"
alias cdm="cd $MISC"
alias cdo="cd $OTHERS"
alias cds="cd $SHARE"
alias cdt="cd $TOOLS"
alias cdw="cd $WORKS"
alias cdn="cd $MNT"

# disk alias
alias df="df -h"
alias du="du -h"
alias e="exit"
alias free="free -h"

# ls alias
alias l="ls -1"
alias sl="ls"
alias y="yazi"
# alias la="ls -stlhA"
# alias ll="ls -stlh"

# less alias
alias batp="bat -p --paging=always"
alias les="less -S"

# open alias
alias o="open"

# scp alias
alias scp="noglob scp"

# vim alias
alias n="nvim"
alias nv="nvim"
alias v="vim"
alias vi="vim"
alias memo="vim ${HOME}/.memo.md"

# slurm alias
alias scancela="scancel -u $USER"
alias squeue_full="squeue -o '%.18i %.9P %.50j %.8u %.8T %.10M %.6D %R %y %Z %C %b'"

# tmux alias
alias ta="tmux a"
alias tad="tmux a -d"
alias tkas="tmux kill-server"
alias tls="tmux ls"

# git alias
alias gacp='git add -A && git commit -m add && git push'
alias gcp='git commit -m add && git push'
alias gc='git commit -m add'
alias gac='git add -A && git commit -m add'
alias gcs='git commits -m add'
alias gacs='git add -A && git commits -m add'
alias gacsp='git add -A && git commits -m add && git push'

# others
alias p="top"
alias rusts="rust-script"
alias sshxy="ssh -XY"
alias tree="pwd;find . | sort | sed '1d;s/^\.//;s/\/\([^/]*\)$/|--\1/;s/\/[^/|]*/|  /g'"
alias wget="wget --hsts-file=$XDG_CONFIG_HOME/wget-hsts"
alias c="claude"
alias x="codex"
alias a="agy"

if (( $+commands[agy] )) && [[ -f $HOME/.gemini/antigravity-cli/dotfiles.json ]]; then
    agy() {
        local shared=$HOME/.gemini/antigravity-cli/dotfiles.json
        if [[ -f $shared && ( $# == 0 || $1 == -* ) ]] && (( ! ${argv[(I)(--settings|--settings=*)]} )); then
            set -- --settings "$shared" "$@"
        fi
        command agy "$@"
    }
fi

codex() {
    local dir=${CODEX_HOME:-$HOME/.codex}
    local shared=$dir/dotfiles.toml base=$dir/.dotfiles.last.toml profile=$dir/dotfiles.config.toml
    if [[ ! -f $shared ]] || (( ${argv[(I)(-p*|--profile|--profile=*|--remote|--remote=*)]} )); then
        command codex "$@"
        return
    fi
    case $1 in
        agents|login|logout|plugin|app-server|remote-control|app|completion|update|doctor|debug|migrate-rollouts|exec-server|features|help)
            command codex "$@"; return ;;
    esac

    # Codex writes trust to the active profile. Only the shared input may be a symlink.
    if [[ -L $profile || -L $base ]]; then
        print_error "Codex profile and baseline must be local files"
        return 1
    elif [[ ! -e $profile ]] || ! cmp -s "$shared" "$base"; then
        if [[ -e $profile ]]; then
            jaq -i --from toml --to toml --rawfile old "$base" --rawfile new "$shared" '
                def local_only($base):
                    with_entries(.key as $k |
                        if $base[$k] == null then .
                        elif (.value | type) == "object" then .value |= local_only($base[$k]) | select(.value != {})
                        else empty end);
                local_only($old | fromtoml) * ($new | fromtoml)
            ' "$profile" || return 1
        else
            install -m 600 "$shared" "$profile" || return 1
        fi
        cp "$shared" "$base" || return 1
    fi
    command codex --profile dotfiles "$@"
}

# local specific file
if [ -e ${ZDOTDIR:-$HOME}/.zshrc_local ]; then
    source ${ZDOTDIR:-$HOME}/.zshrc_local
fi

# hook
precmd() {
    # reset cursor
    echo -ne "\e[6 q"
}

chpwd() {
    if (( $+commands[eza] )); then
        eza -a --color=auto
    else
        ls -a --color=auto
    fi
}

# my function
pack() {
    # Usage: pack <path> [gz|bz2|xz|zst|tar|zip]  (default: gz)
    local src=${1%/} fmt=${2:-gz}
    if [[ -z $src || ! -e $src ]]; then
        print_error "Usage: pack <path> [gz|bz2|xz|zst|tar|zip]"
        return 1
    fi
    case $fmt in
        gz)  tar -cvzf ${src}.tar.gz $src ;;
        bz2) tar -cvjf ${src}.tar.bz2 $src ;;
        xz)  tar -cvJf ${src}.tar.xz $src ;;
        zst) tar --zstd -cvf ${src}.tar.zst $src ;;
        tar) tar -cvf ${src}.tar $src ;;
        zip) zip -r ${src}.zip $src ;;
        *)   print_error "unknown format: $fmt (gz|bz2|xz|zst|tar|zip)"; return 1 ;;
    esac
}

unpack() {
    # Extract by extension; tar itself auto-detects the compression
    local src=$1
    if [[ ! -f $src ]]; then
        print_error "Usage: unpack <archive>"
        return 1
    fi
    case $src in
        *.tar.gz|*.tgz|*.tar.bz2|*.tbz2|*.tar.xz|*.txz|*.tar.zst|*.tar) tar -xvf $src ;;
        *.zip) unzip $src ;;
        *.7z)  7z x $src ;;
        *.gz)  gunzip -kv $src ;;
        *.bz2) bunzip2 -kv $src ;;
        *.xz)  unxz -kv $src ;;
        *.zst) unzstd $src ;;
        *)     print_error "unsupported archive: $src"; return 1 ;;
    esac
}

prepare_AGENTS_CLAUDE_md() {
    # Keep the actual instructions in AGENTS.md and make CLAUDE.md import it.
    # Migrate the old reverse-import layout and a standalone CLAUDE.md.
    local agents_text claude_text materialize_from tmp tmp_dir
    local agents_changed=0 claude_changed=0

    if [[ (-e AGENTS.md || -L AGENTS.md) && ! -f AGENTS.md ]]; then
        print_error "AGENTS.md is not a regular file"
        return 1
    fi
    if [[ (-e CLAUDE.md || -L CLAUDE.md) && ! -f CLAUDE.md ]]; then
        print_error "CLAUDE.md is not a regular file"
        return 1
    fi

    [[ -f AGENTS.md ]] && agents_text=$(<AGENTS.md)
    [[ -f CLAUDE.md ]] && claude_text=$(<CLAUDE.md)

    if [[ $agents_text == '@CLAUDE.md' ]]; then
        if [[ ! -f CLAUDE.md ]]; then
            print_error "AGENTS.md imports missing CLAUDE.md"
            return 1
        fi
        if [[ $claude_text == '@AGENTS.md' ]]; then
            print_error "AGENTS.md and CLAUDE.md import each other"
            return 1
        fi
        materialize_from=CLAUDE.md
    elif [[ ! -e AGENTS.md && ! -L AGENTS.md ]]; then
        if [[ -f CLAUDE.md && $claude_text != '@AGENTS.md' ]]; then
            materialize_from=CLAUDE.md
        else
            : > AGENTS.md
            print_info "AGENTS.md: created empty"
            agents_changed=1
        fi
    elif [[ -L AGENTS.md ]]; then
        materialize_from=AGENTS.md
    fi

    if [[ -n $materialize_from ]]; then
        tmp_dir=${TMPDIR:-/tmp}
        tmp=$(mktemp "${tmp_dir%/}/prepare_AGENTS_CLAUDE.XXXXXX") || return 1
        if ! cp -p -- $materialize_from $tmp; then
            rm -f -- $tmp
            return 1
        fi
        if ! mv -f -- $tmp AGENTS.md; then
            rm -f -- $tmp
            return 1
        fi
        print_info "AGENTS.md: materialized from $materialize_from"
        agents_changed=1
    fi

    if [[ -L CLAUDE.md || ! -f CLAUDE.md || $claude_text != '@AGENTS.md' ]]; then
        tmp_dir=${TMPDIR:-/tmp}
        tmp=$(mktemp "${tmp_dir%/}/prepare_AGENTS_CLAUDE.XXXXXX") || return 1
        print -r -- '@AGENTS.md' >| $tmp
        chmod 644 $tmp
        if ! mv -f -- $tmp CLAUDE.md; then
            rm -f -- $tmp
            return 1
        fi
        print_info 'CLAUDE.md: set to "@AGENTS.md"'
        claude_changed=1
    fi

    (( agents_changed || claude_changed )) || print_info "nothing to do"
}

benchmark() {
    (for i in $(seq 1 10); do time "${SHELL:-zsh}" -i -c exit; done)
}

dont_sleep() {
    # macos
    caffeinate -i -d
}

function tenki(){
    local target=$1
    curl "https://ja.wttr.in/${target}?2nF"
}

# Toggle the executable bit on scripts in the current directory.
# Usage: script_exec_on [ext ...]  (default: sh py bash)
# Glob qualifier (N.) = nullglob + regular files only, so no find/ls needed.
_script_chmod() {
    local mode=$1 verb=$2; shift 2
    local ft changed=0
    local -a fts files
    fts=( $@ )
    (( ${#fts} )) || fts=( sh py bash )
    for ft in $fts; do
        # ./ prefix keeps dash-leading names from being parsed as chmod options
        files=( ./*.${ft}(N.) )
        (( ${#files} )) || continue
        chmod $mode $files
        files=( ${files#./} )
        print_info "${verb} : ${files[*]}"
        changed=1
    done
    (( changed )) || print_warn "no script files found (${fts[*]})"
}

script_exec_on() {
    _script_chmod a+x "exec on" $@
}

script_exec_off() {
    _script_chmod a-x "exec off" $@
}

rp() {
    # if command -v realpath &> /dev/null; then
    if [[ $(uname) == "Linux" ]]; then
        realpath -e "$1"
    else
        readlink -f "$1"
    fi
}

hgrep() {
    if [ -n "$1" ]; then
        history 1 | grep -i "$1" | less -S +G
    else
        history 1 | less -S +G
    fi
}

calc() {
    echo "" | awk "{OFMT=\"%.6f\"} {print $1}"
}

update_dotfiles() {
    git -C $WORKS/dotfiles pull origin main
    print_info "dotfiles is updated"
}

prepare_all() {
    prepare_base_dir
    make_local_file
}

make_local_file() {
    arr=( .zshrc_local .zshenv_local )
    flag=1
    for i in ${arr[@]};
    do
        if [ ! -e ${ZDOTDIR:-$HOME}/${i} ]; then
            touch ${ZDOTDIR:-$HOME}/${i}
            print_info "touch ${ZDOTDIR:-$HOME}/${i}"
            flag=0
        fi
    done

    if [ $flag -eq 1 ]; then
        print_info "nothing was created"
    fi
}

prepare_base_dir() {
    arr=( $MISC $TOOLS $OTHERS $BIN $SHARE $KEEP )
    for i in ${arr[@]};
    do
        if [ ! -d $i ]; then
            mkdir -p $i
            print_info "$i was created"
        else
            print_warn "$i is already created"
        fi
    done
    print_info "base directories were prepared"
}

vim_ai_off() {
    export VIM_AI=0
}

vim_ai_on() {
    export VIM_AI=1
}

systemctl_restart() {
    if [ -z "$1" ]; then
        echo "Usage: systemctl_restart <service_name>"
        return
    fi
    sudo systemctl enable $1 && sudo systemctl restart $1 && sudo systemctl status $1
}

tide() {
  local USAGE='
tide:
    My Integrated Development Environment using Tmux (tmux_ide)

USAGE:
    tide -n [WINDOW_NAME] -t [WINDOW_TYPE]

DESCRIPTION:
    Terminal partitioning for development environment using Tmux.

EXAMPLE:
    tide                     Make tmux named "home"
    tide -n Rust             Make tmux named "Rust"
    tide -t 2                Make window type 2 (2x2 window)

OPTIONS:
    -h, --help              Print help
    -n, --name [NAME]       Name of tmux window [default: home]
    -t, --type {1,2,3,4}    Type of window. Choose {1,2,3,4}.
    type1 means 2+3 window, type2 means 2x2 window, type3 means 1+1 window(horizontal), type4 means 1+1 window(vertical) [default: 1]
    -x, --top-off           Do not put on top on the right edge [default: not set]
    -c, --cmd [command]     Command to run after log into tmux
'

  local tmux_window_name="home"
  local window_type="1"
  local top_off=0
  local cmd=""

  if ! command -v tmux >/dev/null; then
    print_error "tmux is not found"
    return 1
  fi

  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) echo "$USAGE"; return 0 ;;
      -n|--name)
        [[ -z "$2" ]] && { print_error "WINDOW_NAME is necessary, if -n/--name option is present"; return 1; }
        tmux_window_name="$2"; shift 2 ;;
      -t|--type)
        [[ -z "$2" ]] && { print_error "window_type is necessary, if -t/--type option is present"; return 1; }
        [[ "$2" =~ ^[1-4]$ ]] || { print_error 'window_type must be "1", "2", "3" or "4", if -t/--type option is present'; return 1; }
        print_info "window type is \"type${2}\""
        window_type="$2"; shift 2 ;;
      -x|--top-off) top_off=1; shift ;;
      -c|--cmd)
        [[ -z "$2" ]] && { print_error "command is necessary, if -c/--cmd option is present"; return 1; }
        cmd="$2"; shift 2 ;;
      --) shift; break ;;
      -*) print_error "Unknown option: $1"; return 1 ;;
      *) break ;;
    esac
  done

  if tmux has-session -t "=$tmux_window_name" 2>/dev/null; then
    print_warn "tmux named \"$tmux_window_name\" already exists"
    return 0
  fi

  # Send $cmd to panes 0..last_pane
  _tide_send_cmd() {
    local last_pane=$1
    [[ -z "$cmd" ]] && return
    for i in $(seq 0 $last_pane); do
      tmux send-keys -t "$i" "$cmd" C-m
    done
  }

  print_info "Start making tmux named \"$tmux_window_name\""
  tmux new -s "$tmux_window_name" -d

  case "$window_type" in
    1)
      tmux split-window -h
      tmux split-window -v
      tmux split-window -v
      tmux select-pane -t 0
      tmux split-window -v
      tmux select-pane -t 2 && tmux resize-pane -D 35
      tmux select-pane -t 4 && tmux resize-pane -D 8
      [[ $top_off -eq 0 ]] && tmux send-keys -t 4 "top" C-m
      tmux select-pane -t 0
      _tide_send_cmd $(( top_off == 0 ? 3 : 4 ))
      ;;
    2)
      tmux split-window -h
      tmux split-window -v
      tmux select-pane -t 0
      tmux split-window -v
      [[ $top_off -eq 0 ]] && tmux send-keys -t 3 "top" C-m
      tmux select-pane -t 0
      _tide_send_cmd $(( top_off == 0 ? 2 : 3 ))
      ;;
    3)
      tmux split-window -h
      tmux select-pane -t 0
      _tide_send_cmd 1
      ;;
    4)
      tmux split-window -v
      tmux select-pane -t 0
      _tide_send_cmd 1
      ;;
  esac

  unfunction _tide_send_cmd 2>/dev/null

  print_info "Make tmux named \"$tmux_window_name\""
  print_info "tmux ls Result"
  tmux ls

  tmux attach
}


srvload() {
  emulate -L zsh
  local iv=${1:-3} ds=${2:-25} topn=12

  # OS detection: Linux uses procfs/sysstat; macOS uses sysctl/top/BSD ps.
  local os; case "$(uname -s)" in
    Darwin) os=Mac ;;
    Linux)  os=Linux ;;
    *)      os=$(uname -s) ;;
  esac

  # 1) load vs CPU idle — high load + high idle => I/O-bound, not CPU
  local l1 l5 l15 ncpu idle dwait
  if [[ $os == Linux ]]; then
    local rest; read -r l1 l5 l15 rest < /proc/loadavg
    ncpu=$(nproc)
    idle=$(mpstat 1 1 2>/dev/null | awk '/^Average:/{print $NF}')
    dwait='^D'   # Linux: D = uninterruptible (I/O) wait
  else
    # macOS / BSD: vm.loadavg prints "{ 1.23 1.45 1.67 }"
    local lraw; lraw=$(sysctl -n vm.loadavg 2>/dev/null); lraw=${lraw//[\{\}]/}
    read -r l1 l5 l15 _ <<< "$lraw"
    ncpu=$(sysctl -n hw.ncpu 2>/dev/null)
    # top -l 2 (-n 0 = summary only): take the 2nd, interval-based CPU sample
    idle=$(top -l 2 -n 0 -s 1 2>/dev/null | awk '
      /CPU usage/{ line=$0 }
      END { if (match(line,/[0-9.]+% idle/)) { s=substr(line,RSTART,RLENGTH); gsub(/% idle/,"",s); print s } }')
    dwait='^U'   # macOS: U = uninterruptible wait (BSD equivalent of Linux D)
  fi
  print -P "%F{cyan}== load vs CPU ==%f"
  printf '  load 1/5/15: %s / %s / %s  (cores=%s)   CPU idle: %s%%\n' "$l1" "$l5" "$l15" "$ncpu" "${idle:-?}"

  # 2) CPU% by user — Linux: pidstat (true current CPU); macOS: ps %cpu snapshot
  if [[ $os == Linux ]]; then
    print -P "\n%F{cyan}== CPU%% by user (${iv}s) ==%f"
    pidstat -U $iv 1 2>/dev/null | awk '
      $1!="Average:" && $3 ~ /^[0-9]+$/ { cpu[$2]+=$8; n[$2]++ }
      END { for (u in cpu) printf "  %-12s %6.1f%%  (%d procs)\n", u, cpu[u], n[u] }' \
      | sort -k2 -nr | head -$topn
  else
    print -P "\n%F{cyan}== CPU%% by user (snapshot) ==%f"
    ps -A -o user=,%cpu= 2>/dev/null | awk '
      { cpu[$1]+=$2; n[$1]++ }
      END { for (u in cpu) printf "  %-12s %6.1f%%  (%d procs)\n", u, cpu[u], n[u] }' \
      | sort -k2 -nr | head -$topn
  fi

  # 3) NFS client load — the real signal (not visible in bi/bo)
  print -P "\n%F{cyan}== NFS client load ==%f"
  if [[ $os == Linux ]]; then
    local r1 r2
    r1=$(awk '/^rpc /{print $2}' /proc/net/rpc/nfs 2>/dev/null); sleep $iv
    r2=$(awk '/^rpc /{print $2}' /proc/net/rpc/nfs 2>/dev/null)
    [[ -n $r1 && -n $r2 ]] && printf '  NFS RPC calls/s: %d\n' $(( (r2 - r1) / iv ))
    if command -v nfsiostat >/dev/null; then
      nfsiostat $iv 2 2>/dev/null | awk '
        /mounted on/ { mnt=$NF; sub(/:$/,"",mnt) }
        /rpc bklog/  { getline; seen[mnt]=$1 }
        END { for (m in seen) printf "  %-20s %8.0f ops/s\n", m, seen[m] }'
    fi
  elif mount 2>/dev/null | grep -q ' nfs'; then
    nfsstat -c 2>/dev/null | sed 's/^/  /'
  else
    print "  (no NFS mounts; per-second RPC rate is Linux-only)"
  fi

  # 4) I/O-wait (D/U-state) occupancy by user/command — who/what issues the ops.
  #    Sample full command line (not just comm) so any culprit shows with its args.
  print -P "\n%F{cyan}== I/O-wait (${dwait#^}-state) by user/command (${ds} samples) ==%f"
  local dstat; dstat=$(for ((i=0;i<ds;i++)); do ps -A -o stat=,user=,command= 2>/dev/null; sleep 0.15; done)
  print -P "  by user:"
  print -r -- "$dstat" | awk -v p="$dwait" '$1 ~ p {c[$2]++} END{for(u in c)printf "    %-12s %d\n",u,c[u]}' | sort -k2 -nr | head
  print -P "  by command:"
  print -r -- "$dstat" | awk -v p="$dwait" '$1 ~ p { cmd=$0; sub(/^[^ ]+ +[^ ]+ +/,"",cmd); c[cmd]++ } END{for(k in c)printf "    %4d  %s\n",c[k],k}' | sort -rn | head

  # 5) heavy I/O / maintenance jobs running now — generic, not just git.
  #    Catches name-known offenders even when momentarily off the D/U state above.
  #    Override the watchlist with $SRVLOAD_IO_PAT (a grep -E pattern).
  print -P "\n%F{cyan}== heavy I/O / maintenance jobs running now ==%f"
  local iopat=${SRVLOAD_IO_PAT:-'git +(gc|prune|repack|pack-objects|fsck)|(^| |/)(rsync|rclone|restic|borg|duplicity|rdiff-backup|unison|tar|cpio|dd|cp|mv|scp|sftp|du|find|updatedb|mksquashfs|mkfs|zstd|pigz|gzip|xz|bzip2|7z)( |$)'}
  ps -A -o user=,pid=,stat=,etime=,command= 2>/dev/null \
    | grep -Ei "$iopat" | grep -v grep || print "  (none)"

  # 6) verdict
  awk -v l="$l1" -v n="$ncpu" -v idle="${idle:-100}" 'BEGIN{
    if (l>n*0.7 && idle>60) print "\n  => load HIGH but CPU idle: I/O-bound (NFS/disk). See I/O-wait user above.";
    else if (l>n*0.7)       print "\n  => load HIGH and CPU busy: CPU-bound. See CPU% by user.";
    else                    print "\n  => load nominal.";
  }'
}


# Stop rebinding autosuggestions after deferred plugins and compinit have installed their widgets.
$DEFER typeset -g ZSH_AUTOSUGGEST_MANUAL_REBIND=1
$DEFER unfunction source

# Typeahead blocks zsh-defer. Finish untimed tasks before Zsh parses the first line.
if (( $+functions[_zsh-defer-apply] )); then
    autoload -Uz add-zle-hook-widget
    _finish_deferred_startup() {
        emulate -L zsh
        local task opts
        while [[ ${_zsh_defer_tasks[1]} == '0 '* ]]; do
            task=${_zsh_defer_tasks[1]#0 }
            opts=${task%% *}
            # Skip precmd and prompt redraws while accepting input.
            _zsh-defer-apply "${opts//[mpr]/} ${task#* }"
            shift _zsh_defer_tasks
        done
    }
    add-zle-hook-widget line-finish _finish_deferred_startup
    zsh-defer -a add-zle-hook-widget -d line-finish _finish_deferred_startup
fi

if [ $DEBUG -eq 1 ]; then
    zprof
fi
#==================================================
