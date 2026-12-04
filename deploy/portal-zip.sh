#!/usr/bin/env bash
# Builds the game-portal folder + zip in dist/ (see deploy/portal-zip.js). Add --no-bridge for the build without Playgama Bridge (CrazyGames and the rest).
exec node "$(dirname "$0")/portal-zip.js" "$@"
