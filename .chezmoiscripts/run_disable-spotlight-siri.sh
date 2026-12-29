#!/bin/bash
# Disable Spotlight and Siri as far as SIP allows. Idempotent: chezmoi
# re-runs this on each apply. System daemons can still appear in Activity
# Monitor; fully removing them would require turning SIP off.
# Kept out of run_once_setup.sh so changing this file does not replay the
# whole macOS setup.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    exit 0
fi

echo "spotlight: current status"
mdutil -a -s || true

# -d disables both indexing and searching. -i off alone can leave search on.
if sudo -n true 2>/dev/null; then
    sudo mdutil -a -i off || true
    sudo mdutil -a -d || true
else
    echo "spotlight: sudo password required for mdutil; skipping volume disable"
fi

echo "spotlight: hiding menu bar icon and shortcuts"
defaults -currentHost write com.apple.Spotlight MenuItemHidden -int 1
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 \
    '{ enabled = 0; value = { parameters = (65535, 49, 1048576); type = standard; }; }'
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 65 \
    '{ enabled = 0; value = { parameters = (65535, 49, 1572864); type = standard; }; }'

echo "siri: disabling requests, voice trigger, menu bar, and suggestions"
defaults write com.apple.assistant.support "Assistant Enabled" -bool false
defaults write com.apple.assistant.support "Siri Data Sharing Opt-In Status" -int 2
defaults write com.apple.Siri StatusMenuVisible -bool false
defaults write com.apple.Siri UserHasDeclinedEnable -bool true
defaults write com.apple.Siri VoiceTriggerUserEnabled -bool false
defaults write com.apple.Siri TypeToSiriEnabled -bool false
defaults write com.apple.SetupAssistant DidSeeSiriSetup -bool true
defaults -currentHost write com.apple.controlcenter Siri -int 8
defaults -currentHost write com.apple.controlcenter ShowSuggestions -bool false

killall Siri >/dev/null 2>&1 || true
killall "Siri AI" >/dev/null 2>&1 || true
killall Spotlight >/dev/null 2>&1 || true
killall SystemUIServer >/dev/null 2>&1 || true

echo "spotlight: status after disable"
mdutil -a -s || true
echo "siri: Assistant Enabled=$(defaults read com.apple.assistant.support 'Assistant Enabled')"
