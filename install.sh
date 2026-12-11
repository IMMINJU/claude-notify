#!/usr/bin/env bash
# Claude Notify installer
# Usage: curl -fsSL https://raw.githubusercontent.com/IMMINJU/claude-notify/main/install.sh | bash

set -euo pipefail

REPO="IMMINJU/claude-notify"
INSTALL_DIR="$HOME/.claude-notify"
BRANCH="main"
BASE_URL="https://raw.githubusercontent.com/$REPO/$BRANCH"

echo "Installing Claude Notify..."

mkdir -p "$INSTALL_DIR/themes/default" "$INSTALL_DIR/themes/cat"

# Download main script
curl -fsSL "$BASE_URL/claude-notify.sh" -o "$INSTALL_DIR/claude-notify.sh"
chmod +x "$INSTALL_DIR/claude-notify.sh"

# Download themes
for theme in default cat; do
  curl -fsSL "$BASE_URL/themes/$theme/messages.json" -o "$INSTALL_DIR/themes/$theme/messages.json"
  curl -fsSL "$BASE_URL/themes/$theme/icon.png" -o "$INSTALL_DIR/themes/$theme/icon.png"
done

# Run setup
bash "$INSTALL_DIR/claude-notify.sh" --setup

echo ""
echo "Installed to: $INSTALL_DIR"
echo "Run 'bash $INSTALL_DIR/claude-notify.sh --theme list' to see themes."
