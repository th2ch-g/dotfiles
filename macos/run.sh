#!/bin/bash
set -e

source "${DOTFILES_DIR:-$(cd "$(dirname "$0")/.." && pwd)}/lib/utils.sh"

if [ "$(uname)" != "Darwin" ]; then
    print_error "this script is only for macOS"
    exit 1
fi

USAGE='Usage: ./macos/run.sh [--macos] [--dockutil] [--google-ime]
        --macos        Apply macOS defaults and system settings
    -d, --dockutil     Remove all Dock items and rebuild the Dock
        --google-ime   Enable and select Hiragana (Google)
    -h, --help         Show this help message'

macos=0
dockutil=0
google_ime=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --macos) macos=1 ;;
        -d | --dockutil) dockutil=1 ;;
        --google-ime) google_ime=1 ;;
        -h | --help)
            echo "$USAGE"
            exit 0
            ;;
        --)
            shift
            break
            ;;
        *)
            print_error "Unknown option: $1"
            exit 1
            ;;
    esac
    shift
done

if [[ $# -gt 0 ]]; then
    print_error "Unexpected argument: $1"
    exit 1
fi
if ((! macos && ! dockutil && ! google_ime)); then
    echo "$USAGE"
    exit 0
fi

configure_macos() {
    # Dock
    defaults write com.apple.dock orientation -string left
    defaults write com.apple.dock autohide -bool true
    defaults write com.apple.dock show-recents -bool false

    # Cursor
    sudo defaults write com.apple.universalaccess mouseDriverCursorSize -float 5
    sudo defaults write com.apple.universalaccess accessibilityCursorSize -float 3.0

    # Keyboard
    defaults write NSGlobalDomain KeyRepeat -int 2
    defaults write NSGlobalDomain InitialKeyRepeat -int 15

    defaults write com.apple.inputmethod.Kotoeri JIMPrefLiveConversionKey -bool false
    defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false

    # banner
    defaults write com.apple.notificationcenterui bannerTime -int 120
    killall NotificationCenter

    # Trackpad
    defaults write com.apple.AppleMultitouchTrackpad FirstClickThreshold -int 0
    defaults write com.apple.AppleMultitouchTrackpad SecondClickThreshold -int 0
    defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad FirstClickThreshold -int 0
    defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad SecondClickThreshold -int 0

    defaults write com.apple.AppleMultitouchTrackpad TrackpadSilentClicking -bool true
    defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadSilentClicking -bool true

    defaults write com.apple.AppleMultitouchTrackpad TrackpadRightClick -bool true
    defaults write com.apple.AppleMultitouchTrackpad TrackpadCornerSecondaryClick -int 0
    defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadRightClick -bool true
    defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad TrackpadCornerSecondaryClick -int 0

    defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
    defaults write com.apple.driver.AppleBluetoothMultitouch.trackpad Clicking -bool true

    # Window
    defaults write com.apple.WindowManager GloballyEnabled -bool false
    defaults write com.apple.WindowManager EnableStandardClickToShowDesktop -bool false
    defaults -currentHost write com.apple.screensaver idleTime -int 0

    # Menubar
    defaults write NSGlobalDomain _HIHideMenuBar -bool true
    defaults -currentHost write com.apple.controlcenter.BatteryShowPercentage -bool true
    # killall exits 1 when the process is not running; do not abort under set -e
    killall ControlCenter || true

    # DS Store
    defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
    defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true

    # Screenshot
    defaults write com.apple.screencapture location ~/Downloads/
    defaults write com.apple.screencapture type png
    defaults write com.apple.screencapture name "ss"
    defaults write com.apple.screencapture disable-sound -bool true

    # Xquartz
    defaults write org.macosforge.xquartz.X11 enable_iglx -bool true

    # Sound
    defaults write com.apple.systemsound com.apple.sound.uiaudio.enabled -bool false
    defaults write NSGlobalDomain com.apple.sound.beep.feedback -bool false
    defaults write -g com.apple.sound.uiaudio.enabled -int 0
    sudo nvram SystemAudioVolume=%01
    killall SystemUIServer || true

    # office
    defaults write com.microsoft.autoupdate2 HowToCheck -string "Manual"
}

configure_dock() {
    if ! need_cmd dockutil; then
        print_warn "Install dockutil using Homebrew to rebuild the Dock."
        return 0
    fi
    dockutil --remove all --no-restart
    dockutil --add '/System/Applications/System Settings.app' --allhomes --no-restart
    dockutil --add '/Applications/Google Chrome.app' --allhomes --no-restart
    dockutil --add '/Applications/Slack.app' --allhomes --no-restart
    dockutil --add '/Applications/iTerm.app' --allhomes --no-restart
    dockutil --add '/Applications/Docker.app' --allhomes --no-restart
    dockutil --add '/Applications/Utilities/XQuartz.app' --allhomes --no-restart
    dockutil --add "$HOME/Desktop" --allhomes --no-restart
    dockutil --add "$HOME/Downloads" --allhomes --no-restart
    killall Dock
}

configure_google_ime() {
    if ! need_cmd swift; then
        print_warn "Swift is unavailable. Add Hiragana (Google) in System Settings > Keyboard > Input Sources."
        open "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?InputSources" || true
    elif swift "$(dirname "$0")/google-ime.swift"; then
        print_info "Google Japanese Input (Hiragana) selected as the current input source."
    else
        print_warn "Check Hiragana (Google) in System Settings > Keyboard > Input Sources."
    fi
}

if ((macos)); then configure_macos; fi
if ((dockutil)); then configure_dock; fi
if ((google_ime)); then configure_google_ime; fi

print_info "done"
