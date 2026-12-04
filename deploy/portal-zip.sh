#!/usr/bin/env bash
# Builds the zip for game portals (itch.io, Game Jolt, Newgrounds, CrazyGames, Playgama, ...): public/ at the root, index.html on top,
# with the Playgama Bridge SDK as the first script in <head> and window.GAME_BASE pointing at the live server.
# Usage (Git Bash, from anywhere): bash deploy/portal-zip.sh [out.zip]   -> default island-night-portal.zip in the repo root
set -e
cd "$(dirname "$0")/.."
out="${1:-island-night-portal.zip}"; base="${GAME_BASE:-https://island.alkouri.com}"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
cp -r public/. "$tmp/"
rm -f "$tmp/code.html" "$tmp/delete-account.html"   # website-only pages
sed -i "0,/<head>/s##<head>\n<script src=\"https://bridge.playgama.com/v1/stable/playgama-bridge.js\"></script>\n<script>window.GAME_BASE='$base';</script>#" "$tmp/index.html"
grep -q "window.GAME_BASE='$base'" "$tmp/index.html" || { echo "could not inject into index.html"; exit 1; }
rm -f "$out"; outAbs="$(cd "$(dirname "$out")" && pwd -W 2>/dev/null || pwd)/$(basename "$out")"
( cd "$tmp" && if [ -x /c/Windows/System32/tar.exe ]; then /c/Windows/System32/tar.exe -a -cf "$outAbs" *; else zip -qr "$outAbs" .; fi )
echo "built $out ($(du -k "$out" | cut -f1) KB) with GAME_BASE=$base"
