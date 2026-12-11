# Framework integration audit â€” 11 December 2026

The mods use the framework as a shared runtime and compatibility broker. They do not use it as a complete replacement for all game interfaces. The optional Mod Manager is not required for gameplay.

| Responsibility | Actual use |
| --- | --- |
| Game identity | Framework's local background service hashes the executable and reads Steam branch/build evidence. JSON packs select exact hashes; branch or engine version alone never enables native code. |
| Native helpers | PCL calls `GetNativeHelper` for framework-owned per-build DLLs. Missing/unverified helpers remain blocked. DLLs retain their own byte/layout guards. |
| Creative interface | Framework owns Creative/Story UI and folder-tab hosting. ForgeExpanded supplies its build-gallery integration; Forged Together supplies an independent lobby tab. PCL is an optional provider. |
| Registration | Each mod binds its manifest with `BindMod`, exposing identity, dependencies and capabilities. Registration alone does not stop a Lua mod or enforce every dependency. |
| Game/save services | Framework supplies game/Forge discovery, synchronization, version-specific archive helpers and worker jobs. ForgeExpanded still owns its multi-build journal, placement, gizmo and selection. |
| Settings/IPC | Framework stores shared settings and routes serialized page messages across Lua states. Transient Unreal references stay in their owning state and game thread. |
| Multiplayer | Forged Together owns LAN protocol, lobbies, ownership and camera presence. It loads independently of ForgeExpanded; an optional adapter adds multi-sword placement. |

## Framework 0.1.29: one-time ownership migration

The earlier integration was incomplete. This revision places the game-facing implementations inside the framework so a game port does not require replacing each mod's entrypoint.

- ForgeExpanded's `main.lua` is a stable bootstrap calling `StartIntegration('forge.expanded')`. The framework owns its engine-facing runtime, hook aliases, callback adaptation and native Forge service. Geometry/layout/library models, settings, metadata and assets remain in the mod.
- PCL's legacy runtime is now the optional framework integration `preconstruction_library.lua`. Its old entrypoint delegates through `StartIntegration('pcl.library')`. The migrated implementation comes from the tested installed runtime, with source experiments preserved separately in the workspace backup. Explicit script-directory injection keeps all library and asset paths under PCL. Historical standalone code is preserved in frozen fixtures and backups.
- Forged Together requests the framework's `forge.presence` service for game camera access. Its networking protocol, sessions, relay configuration and domain rendering models remain independent mod code.
- `GetGameService('forge.tools')` returns a stable set of Forge operations. Exact-build JSON packs select framework-owned `forge_scene.dll` files. The mod no longer carries a build list, chooses a DLL by game version, or registers raw engine hooks.
- `HookGameEvent` resolves framework aliases and applies pre/post argument adaptation. PCL's direct-anchor behavior is compatibility-pack data rather than a mod-side build list.

After installing this one-time migration, ordinary game ports update framework compatibility packs, native adapters and optional integration modules. Feature changes may still require mod releases. No framework can promise unchanged behavior after arbitrary game redesigns; the tested requirement is that compatibility implementation changes no longer live in each mod package.

Existing generation-1 signatures remain intact. `CheckGameCompatibility`, `GetGameService`, `HookGameEvent` and `StartIntegration` are additive services. Optional integration code runs in the owning mod's Lua state and on the game thread; absent mods do not start their integrations. Frozen historical mods can continue to use the older API.

## New update evidence

Installed Bleeding Edge build: **27260555**. Executable SHA256: `309b3f1c0406e524425c8fdf72a0e71599de09c08c74843225c2e2d311a68acf`. Image size: `0x90b3000`.

The read-only 26977097 adapter audit found **0/48 recorded guards matching at their old addresses**. Those addresses cannot be reused. No 27260555 pack or native helper is enabled by this ownership migration. That native port remains outstanding and will be implemented in the framework.

`CXXHeaderDump` and `CXXHeaderDump_DefaultVER` each contain 439 headers with December 11 timestamps. `UHTHeaderDump_BleedVER` contains 11,307 headers with older August timestamps. Its name alone does not establish current-build evidence. Missing reflected declarations may indicate unloaded assets. Machine-readable evidence is in `work/27260555-audit/` in the task workspace.

## Validation

The framework-only update fixture boots the real, unchanged ForgeExpanded bootstrap against replacement framework implementations. It verifies changed native paths, event paths, reordered callback arguments including false values, phased callbacks and idempotent startup. Unknown builds still load no gameplay hooks or services.

Framework preservation checks and 30 ForgeExpanded/Forged Together fixtures pass after relocating the implementation. Tests also cover pending identity, disabled-mod registry, stale generations, startup suppression and menu lifecycle. The previous 0.1.28 main-menu flag was confirmed live by screenshot and log; 0.1.29 gameplay integration remains untested on a supported game executable. The unresolved floor-clipping issue is preserved, not certified fixed by this migration.

## Build 27260555 framework-only port (0.1.30)

Framework 0.1.30 installs the exact `bleedingedge-27260555` compatibility pack and eight native helpers. The port verifies 49 instruction guard patterns, 15 direct call targets, three RIP-relative globals and 20 PE unwind function entries. Six native behavior fixtures, the framework preservation suite and 30 mod fixtures pass. The helper export sets preserve their previous ABI.

The fresh dump identifies a real hierarchy change: blade interaction implementations moved from UObject to AActor. The framework's cache helper now validates the interaction's Forge/frontend links at 0x2B8/0x2C0 and reads its four line pointers at 0x348. Temporary presentation cleanup includes interaction Actors while protecting the active Forge. Other critical reflected layouts retain their previous offsets and sizes, with reviewed type substitutions for the promoted classes.

Only framework files were changed during installation. Hashes of all 82 installed ForgeExpanded, Forged Together and PCL package files match their pre-update values. Exact evidence is under `work/27260555-port/`. The main-menu flag remains active for other unknown executables. Live verification of this new build is pending; existing floor-clipping behavior is outside this compatibility port.

## Installed 0.1.33 follow-up

The 0.1.30 port is now enabled for the exact 27260555 executable. Framework 0.1.31 fixes Windows bootstrap path expansion and restores the Creative tabs, confirmed in game. Version 0.1.32 places PCL below Ratings without a separate toolbar button, confirmed by screenshot. Version 0.1.33 attaches it to the native collapsible sidebar; automated hierarchy, rollback and teardown tests pass, with visual pin/slide confirmation pending. No dependent mod package files were changed by these framework updates.
