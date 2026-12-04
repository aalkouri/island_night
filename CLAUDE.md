# CLAUDE.md

**Island Night** is a top-down co-op survival game for browsers and phones, with up to 8 players. Players gather, keep the campfire going, craft, build, sail between islands, and survive the waves that come each night. There are 20 classes bought with diamonds, and per-class XP up to level 99. It's live at island.alkouri.com.

**This is not a Godot project.** It has two parts:
- **Web:** a Node.js server, with the client in vanilla JS and PixiJS 7. There's no build step, bundler or TypeScript.
- **Phone app:** Flutter and Flame, in `app/`.

## Start of every session
- **Read `HANDOFF.md`.** It's the main guide and holds the owner's rules. `app/README.md` covers the app and `deploy/README.md` covers the server.
- **Out-of-date docs:**
  - HANDOFF.md says email goes through AWS SES, but it's Resend now.
  - `mobile/` is the old Capacitor shell. Don't upload it to a store.

## Rules (from HANDOFF.md)
- **Commit and push to `main` after every change, without asking.** A push goes live in about a minute through a cron pull with automatic rollback.
- **Commit messages** are one plain-English sentence about what the player sees.
- **Never commit** test-account emails or `config.json`.
- **Checks are headless only.** Don't open a browser to playtest; the user play-tests.
- **Keep the existing dense style:** long single lines, short names and a `//` comment at the end of the line. Don't reformat.
- **Change both sides.** A rule change that should apply on the website and in the app has to be made in both: `server.js` / `public/` and `app/lib/sim/`.
- **Island generation:** bump `ISL_VER` whenever it changes.
- **Saves:** give new `Room` fields defaults so old saves still load. The rules against reloading a save to undo a loss are deliberate; don't loosen them.

## Key files
- `server.js`: the whole authoritative simulation. It has the HTTP server and `/api/*`, the WebSocket protocol, and `class Room` with a 30 Hz tick and 15 Hz snapshots. The balance constants are near the top.
- `auth.js`: email codes, Google and Apple sign-in, sessions.
- `public/game.js`: client rendering, networking, input and HUD.
- `public/extras.js`: traders, chests and turrets on the outer islands.
- `public/map.js`: the map with fog of war.
- `public/audio.js`: sound, all procedural Web Audio.
- `public/classes.js` and `public/recipes.js`: code shared by server and client (UMD, `GC` and `RC`). A syntax error in either one breaks the server too.
- `public/quests.js`: daily quests and guide page names, shared by server and client (UMD, `QC`). A syntax error breaks the server too.
- `public/v2.js`: loaded last. The guide, daily quests, turret heads, aim line, fire recording and the three-sided boats.
- `public/sprites.js`: WebP sprites, named `<name>_front`, `_side` and `_back`. Register each new sprite in its tables. Code-drawn art is the fallback, and `?nosprites` turns sprites off.
- `app/lib/sim/` holds the rules ported to Dart, and `app/lib/game/` the Flame rendering.
- The **modd.io port** is a separate folder outside this repo: `C:/Users/aalko/moddio-ports/island-game`. See HANDOFF.md §10.

## Checks
- Web syntax:
  ```bash
  node --check server.js && node --check auth.js && for f in public/*.js; do node --check "$f"; done
  ```
- Run locally with `PORT=8080 node server.js`. `.claude/launch.json` uses port 8317. `START_*` and `DEBUG_ACT` env vars set the starting state. The web game has no test suite.
- App:
  1. In Git Bash, put `/c/dev/flutter/bin` on PATH and set `PUB_CACHE`, `GRADLE_USER_HOME` and `JAVA_HOME`. The paths are in `app/README.md`.
  2. Run `cd app && flutter test`.
- After changing island code, run `node app/tool/parity.js`. CI fails if `app/test/parity.json` is stale.
- CI is `.github/workflows/app.yml`: analyze, parity, tests, APK build and iOS build.
