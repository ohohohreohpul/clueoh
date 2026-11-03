#!/usr/bin/env bash
# Install claude-switch for the current user.
#   ./install.sh              install the CLI to ~/.local/bin and hook it into your shell rc
#   ./install.sh --menubar    also install the SwiftBar/xbar menu bar plugin
#   ./install.sh --uninstall  remove the CLI, the shell hook and the plugin (keeps profiles)
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="${CLAUDE_SWITCH_BIN_DIR:-$HOME/.local/bin}"
MARK="# claude-switch"
menubar=0; uninstall=0
for a in "$@"; do
  case "$a" in
    --menubar) menubar=1 ;;
    --uninstall) uninstall=1 ;;
    -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

case "$(basename "${SHELL:-zsh}")" in
  bash) RC="$HOME/.bash_profile"; SH=bash ;;
  *) RC="$HOME/.zshrc"; SH=zsh ;;
esac

plugin_dirs() {
  local d
  d="$(defaults read com.ameba.SwiftBar PluginDirectory 2>/dev/null || true)"
  [ -n "$d" ] && echo "$d"
  [ -d "$HOME/Library/Application Support/xbar/plugins" ] && echo "$HOME/Library/Application Support/xbar/plugins"
  return 0
}

if [ "$uninstall" = 1 ]; then
  rm -f "$BIN_DIR/claude-switch" "$BIN_DIR/csw"
  if [ -f "$RC" ]; then
    grep -v "$MARK" "$RC" > "$RC.tmp" && mv "$RC.tmp" "$RC"
  fi
  plugin_dirs | while IFS= read -r d; do rm -f "$d/claude-switch.5s.sh"; done
  echo "Uninstalled. Profiles are kept in ~/.claude-switch (delete it to remove all logins)."
  exit 0
fi

mkdir -p "$BIN_DIR"
install -m 755 "$SRC/bin/claude-switch" "$BIN_DIR/claude-switch"
echo "Installed $BIN_DIR/claude-switch"

line="eval \"\$(\"$BIN_DIR/claude-switch\" init $SH)\" $MARK"
if ! grep -q "$MARK" "$RC" 2>/dev/null; then
  printf '\n%s\n' "$line" >> "$RC"
  echo "Added shell hook to $RC"
else
  echo "Shell hook already in $RC"
fi

if [ "$menubar" = 1 ]; then
  dirs="$(plugin_dirs)"
  if [ -z "$dirs" ]; then
    echo "No SwiftBar/xbar plugin folder found. Install SwiftBar first:  brew install --cask swiftbar"
    echo "then re-run: ./install.sh --menubar"
  else
    printf '%s\n' "$dirs" | while IFS= read -r d; do
      mkdir -p "$d"
      install -m 755 "$SRC/menubar/claude-switch.5s.sh" "$d/claude-switch.5s.sh"
      echo "Installed menu bar plugin to $d"
    done
  fi
fi

echo
echo "Open a new terminal (or: source $RC), then:"
echo "  csw add work            # create a profile"
echo "  csw login work          # log it in"
echo "  csw doctor"
