# Crash diagnostics

Framework 0.1.34 adds diagnostics without changing dependent mods or replacing the game's crash handler.

## Report contents

- Framework/API versions and session process ID, creation time and UTC snapshot time.
- Exact executable SHA256, Steam build and branch, selected compatibility profile and native helper approval information.
- The game's full/short project labels and engine/build labels when available through reflected APIs; otherwise `unknown`.
- UE4SS's Windows file version when available. This is the file resource version, which may omit the development commit identifier.
- Installed UE4SS mod folders, available mod names/versions, `mods.txt` and `enabled.txt` signals, and whether each mod registered with Framework.
- Mod-declared game targets when supplied, required Framework range, and current framework compatibility verdict. A framework-selected build is reported separately from a mod's declaration. Neither installation nor registration establishes which mod caused a crash.

Missing manifests or declarations are explicitly unknown. The report never guesses a mod's target game build from its version. Conflicting enablement signals are reported rather than silently resolved. Native approval refers to the selected compatibility pack, not a claim that every helper has run successfully in the current session.

## Files and crash attachment

The latest snapshot is written as `BMF_ModDiagnostics.json` and `BMF_ModDiagnostics.txt` under `%LOCALAPPDATA%/Bladesong/Saved/Logs/`. Per-session copies live under `ue4ss/Mods/BladesongModFramework/Data/crash-diagnostics/`. These are written while the game is healthy, after state changes and with a one-minute heartbeat. File I/O runs on the existing native background service; UObject label queries stay on the game thread.

On the next game launch, Framework checks recent snapshots against local `Saved/Crashes/UECC-*` reports. Attachment requires the same process ID, compatible process creation/runtime evidence and a snapshot within three minutes before the crash, allowing two seconds of timestamp tolerance. PID reuse, unrelated processes, stale heartbeats, missing runtime evidence, linked paths and malformed reports are rejected. Searches are bounded and run once at startup. Existing attachments and the engine's original XML, logs and minidumps are preserved. No earlier crash is retroactively assigned the current session's mod list.

After a matched crash, include the two `BMF_ModDiagnostics` files with the original crash report. Before the next launch, the corresponding per-session snapshot can be shared manually. An immediate Crash Report Client upload does not automatically include a file attached on a later launch. A crash before framework startup, a long-frozen process with a stale heartbeat, a forced termination without a report, or an unwritable diagnostic directory can leave no automatic attachment.

[Unreal's documented custom GameData mechanism](https://dev.epicgames.com/documentation/unreal-engine/crash-reporting-in-unreal-engine) uses `FPlatformCrashContext::SetGameData` before the crash. This build has no reflected mod API for that setter; this implementation uses sidecar attachments and does not call an unverified native address or modify `CrashContext.runtime-xml`.

## Data boundaries

Inventory reads only mod manifests and enablement markers. Snapshots do not contain sword saves, library contents, mod settings, relay configuration/tokens, account identifiers, arbitrary error messages or full local filesystem paths. No network sender or crash-provoking action is introduced. Folder/name/version labels originate in installed mods and remain mod-supplied text.
