#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mkdir -p "$HOME/raycast-scripts/bin"
swiftc -O "$SCRIPT_DIR/open-chrome-bookmarks.swift" -o "$HOME/raycast-scripts/bin/open-chrome-bookmarks"
