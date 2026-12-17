## Bladesong Mod Framework 0.1.34

- Adds automatic crash diagnostics through a framework-only update; dependent mod packages are unchanged.
- Records installed mod versions and enablement signals, declared build targets, framework compatibility verdicts, exact Steam build/branch and executable hash, game/engine labels when exposed, UE4SS file version when available, and native adapter profile information.
- Writes JSON and readable snapshots to Bladesong Saved/Logs and per-session copies to framework Data/crash-diagnostics. Updates on changes with a one-minute heartbeat.
- On the next launch, adds matching prior-session snapshots to crash folders using process ID, process creation time, runtime and heartbeat checks. Original engine crash context, logs and minidumps remain unchanged.
- Does not intercept crashes or inject unverified engine crash-context calls. A report uploaded immediately after a crash will not automatically contain the later sidecar attachment. Very early crashes before framework startup cannot be captured. Undeclared mod build targets remain unknown.
- Excludes saves, settings, relay credentials, user identity and arbitrary error strings from snapshots. No network upload is added.

Validation: snapshot schema/privacy/throttling fixtures and real Lua-to-native service fixtures cover mod inventory, crash/session matching, PID reuse rejection, existing attachment preservation and byte-for-byte preservation of engine crash XML. A game crash is not deliberately triggered during testing.

## Bladesong Mod Framework 0.1.33

- Adds exact executable support and eight native adapters for Bleeding Edge build 27260555.
- Moves engine-facing ForgeExpanded, PCL and camera-presence integration into the framework so ordinary game ports can update the framework alone.
- Disables dependent mods on unverified game versions and displays the affected mods on the main menu.
- Restores Creative tabs after the game update and normalizes nested Windows bootstrap paths.
- Docks PCL beneath Ratings inside the native right sidebar, sharing its pin and slide hierarchy.
- Preserves existing mod data and generation-1 API signatures.

Validation: framework and SDK checks, six current-build native fixtures, 30 mod fixtures, and real ZIP install/deploy/remove checks pass. Creative tabs and the persistent PCL panel were confirmed in game. The latest native pin/slide attachment still needs visual confirmation. The pre-existing sword floor-clipping issue and two-PC multiplayer gameplay remain unverified.

## Bladesong Mod Framework 0.1.19

- Recognizes Bladesong Bleeding Edge build 26590439 by executable fingerprint.
- Hides the framework's Sword Parts minimize control on Bleeding Edge. It remains available on Main.
- This build profile uses reflected capabilities while native helpers for the new executable are being verified.
