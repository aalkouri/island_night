# Island Night - the phone app (Android and iPhone)

A native app (Flutter + Flame, Dart). The game runs on the phone; nothing in here is HTML. The website game (`../server.js`, `../public/`) is separate and keeps its own progress.

| Path | What it is |
|---|---|
| `lib/sim/` | The game rules, with no drawing code: ported from `server.js` / `recipes.js`. Runs in tests without a screen. |
| `lib/game/` | Drawing, effects and input (Flame). `shaders/` has the sea and the night lighting. |
| `lib/main.dart` | The app, buttons and bars. |
| `test/` | Rules tests, `parity_test.dart` (the same game code makes the same islands as the website) and `picture_test.dart` (starts the real game without a screen; set `SHOTS=<folder>` to save pictures). |
| `tool/parity.js` | Rewrites `test/parity.json` from the website's code: run it when island generation changes there. |

## Stages
1. **Done:** home island, walking and running, gathering, campfire, day and night, lighting and sea.
2. **Done:** fighting, all creatures of the home island, the map, sounds made in code (`lib/game/synth.dart`), crafting, building, cooking, smelting, traps, levels, diamonds and all 20 classes. Diamonds, unlocked classes and levels are kept on the phone (`lib/profile.dart`).
3. **Done:** the outer islands and their creatures, boats, sharks, storms, fishing, campfires on other islands, chests, traders, guns, class abilities, cabins, villages, cult camps, the travelling vendor, and saving a game on the phone (`lib/sim/save.dart`).
4. Accounts, database, cloud saves (a separate small service).
5. Co-op: one phone hosts, the server relays.
6. Google Play and App Store.

## Building on this PC
Flutter is in `C:\dev\flutter`; its downloads go to `C:\dev\.pub-cache` and `C:\dev\.gradle`. In Git Bash:

    export PATH=/c/dev/flutter/bin:$PATH PUB_CACHE=/c/dev/.pub-cache GRADLE_USER_HOME=/c/dev/.gradle JAVA_HOME="/c/Program Files/Android/Android Studio/jbr"
    cd /c/dev/island_night/app && flutter test && flutter build apk --release

Add `--dart-define=TEST=true` to open every class without paying diamonds (for trying things out; never in a store build).

Without the signing variables this makes a test build, `com.alkouri.islandnight.test`, which installs beside the store version. GitHub builds one on every push that changes `app/` (Actions -> "Phone app" -> `island-night-test-apk`) and checks the iPhone build.
