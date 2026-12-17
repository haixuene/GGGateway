#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${1:-$(pwd)}"

echo "[NanoBananaPlugin] Copying plugin sources into $REPO_ROOT/iOS/Sources/NanoBananaPlugin ..."
rm -rf "$REPO_ROOT/iOS/Sources/NanoBananaPlugin"
cp -R "$SCRIPT_DIR/NanoBananaPlugin" "$REPO_ROOT/iOS/Sources/NanoBananaPlugin"

echo "[NanoBananaPlugin] Applying minimal hooks.patch ..."
git -C "$REPO_ROOT" apply --3way "$SCRIPT_DIR/hooks.patch"

echo "[NanoBananaPlugin] Done! Ready to run xcodegen / xcodebuild."
