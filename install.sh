#!/bin/bash
# Installs eyes-open without Homebrew:
#   PREFIX/bin/eyes-open                 (default PREFIX: ~/.local)
#   PREFIX/libexec/eyes-open/lid-dim
#   PREFIX/libexec/eyes-open/WiFiScan.app
# Usage: ./install.sh [PREFIX]      Uninstall: ./install.sh --uninstall [PREFIX]
set -euo pipefail
cd "$(dirname "$0")"

if [ "${1:-}" = --uninstall ]; then
  PREFIX=${2:-$HOME/.local}
  rm -f "$PREFIX/bin/eyes-open"
  rm -rf "$PREFIX/libexec/eyes-open"
  echo "removed eyes-open from $PREFIX (settings in ~/.config/eyes-open and logs in ~/.local/state/eyes-open are kept)"
  exit 0
fi

PREFIX=${1:-$HOME/.local}
command -v swiftc >/dev/null || { echo "swiftc not found. Install the Xcode Command Line Tools first: xcode-select --install"; exit 1; }

./build.sh "$PREFIX/libexec/eyes-open"
mkdir -p "$PREFIX/bin"
install -m 755 bin/eyes-open "$PREFIX/bin/eyes-open"
echo "installed $PREFIX/bin/eyes-open"

case ":$PATH:" in
  *":$PREFIX/bin:"*) ;;
  *) echo
     echo "$PREFIX/bin is not on your PATH yet. Add this line to ~/.zshrc, then open a new terminal:"
     echo "  export PATH=\"$PREFIX/bin:\$PATH\"" ;;
esac
echo
echo "Next: eyes-open --setup (optional, for the phone hotspot fallback), then just run eyes-open."
