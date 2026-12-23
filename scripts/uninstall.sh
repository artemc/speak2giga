#!/bin/bash
#
# Speak2Giga Uninstaller
# Removes the app, its data and the models in its own folder.
# Leaves shared folders alone: the original Speak2 and other apps may use them.

set -e

APP_PATH="/Applications/Speak2Giga.app"
DATA_DIR="$HOME/Library/Application Support/Speak2Giga"
BUNDLE_ID="io.github.artemc.speak2giga"

echo "Speak2Giga Uninstaller"
echo "======================"
echo ""
echo "This will remove:"
echo "  • $APP_PATH"
echo "  • $DATA_DIR (history, dictionary, downloaded models)"
echo "  • Speak2Giga preferences"
echo ""
echo "This will NOT remove:"
echo "  • Parakeet models in ~/Library/Application Support/FluidAudio (shared with Speak2)"
echo "  • The AI Refine model in ~/Library/Caches/huggingface"
echo "  • Models in a custom storage folder, if you chose one"
echo ""

read -p "Continue? (y/N) " -n 1 -r
echo ""

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Cancelled."
    exit 0
fi

osascript -e 'tell application id "io.github.artemc.speak2giga" to quit' 2>/dev/null || true

rm -rf "$APP_PATH" "$DATA_DIR"
defaults delete "$BUNDLE_ID" 2>/dev/null || true

echo ""
echo "Speak2Giga has been uninstalled."
