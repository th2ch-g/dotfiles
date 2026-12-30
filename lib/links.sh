# Shared by link.sh and the update profile.
XDG_CONFIG_HOME="$HOME/.config"
agy_settings="$HOME/.gemini/antigravity-cli/dotfiles.json"
agy_instructions="$HOME/.gemini/config/AGENTS.md"
codex_home=${CODEX_HOME:-"$HOME/.codex"}

# Invoke the callback with each source and destination in a component.
each_target() {
    local tool=$1 visit=$2 skill
    case "$tool" in
        zsh)
            "$visit" "$PWD/zsh" "$XDG_CONFIG_HOME/zsh"
            "$visit" "$PWD/zsh/.zshenv" "$HOME/.zshenv"
            "$visit" "$PWD/sheldon" "$XDG_CONFIG_HOME/sheldon"
            ;;
        neovim) "$visit" "$PWD/nvim/" "$XDG_CONFIG_HOME/nvim" ;;
        alacritty) "$visit" "$PWD/alacritty/" "$XDG_CONFIG_HOME/alacritty" ;;
        ssh) "$visit" "$PWD/ssh/config" "$HOME/.ssh/config" ;;
        bash) "$visit" "$PWD/bash/.bash_profile" "$HOME/.bash_profile" ;;
        claude) "$visit" "$PWD/claude" "$HOME/.claude" ;;
        codex)
            "$visit" "$PWD/codex/config.toml" "$codex_home/dotfiles.toml"
            "$visit" "$PWD/codex/AGENTS.md" "$codex_home/AGENTS.md"
            for skill in "$PWD"/codex/skills/*/SKILL.md; do
                [[ -f "$skill" ]] || continue
                skill=${skill%/SKILL.md}
                "$visit" "$skill" "$codex_home/skills/${skill##*/}"
            done
            ;;
        agy)
            "$visit" "$PWD/agy/settings.json" "$agy_settings"
            "$visit" "$PWD/agy/AGENTS.md" "$agy_instructions"
            ;;
        *) "$visit" "$PWD/$tool" "$XDG_CONFIG_HOME/$tool" ;;
    esac
}
