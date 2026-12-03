# CLAUDE.md

**Island Night**: a co-op survival game for phones and browsers (Node + WebSocket server, PixiJS client). There is also a native Flutter phone app in `app/`.

## Start of every session
- **Read `HANDOFF.md` first.** It has the file map, architecture, protocol, save rules and deploy steps.
- Run `git status` before editing. Don't overwrite uncommitted work.

## Working rules (from the owner)
- **Commit and push to `main` after every change**, without asking. A push to `main` goes live within about a minute, so keep `server.js` and `auth.js` syntactically valid.
- **Headless checks only.** Run `node --check` on what you changed. Don't open a browser to playtest; the owner tests in the game.
- **Never put test-account emails in the repo.** They belong in the server's private `config.json` or the `INFINITE_EMAILS` env var.
- Commit messages: one plain-English sentence describing the player-visible change.
- Code style is dense (long lines, short names, end-of-line `//` comments). Match it; don't reformat.
- `classes.js` and `recipes.js` are shared by server and client. Anything that must agree between them goes there.
- Changing island generation: bump `ISL_VER` (and `MAP_VER` if it applies).
- Don't loosen the anti-save-scum rules in HANDOFF §5 by accident.

## Stray files
- `o23.txt` is an old error log, not used. Safe to delete.
