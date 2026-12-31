#!/bin/bash
set -e

DOTFILES_DIR=${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
source "$DOTFILES_DIR/lib/utils.sh"

if ! need_cmd swift; then
    print_warn "Swift is unavailable. Add Hiragana (Google) in System Settings > Keyboard > Input Sources."
    open "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?InputSources" || true
elif swift "$DOTFILES_DIR/macos/google-ime.swift"; then
    print_info "Google Japanese Input (Hiragana) selected as the current input source."
else
    print_warn "Check Hiragana (Google) in System Settings > Keyboard > Input Sources."
fi
