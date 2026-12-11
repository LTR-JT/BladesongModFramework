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
