# Bleeding Edge 26811434 adapter evidence

Executable SHA-256: `10a1e8198a781b50756ff010d03fcec941439ee465da2c3730f78a34edb67963`.
PE image size: `0x90B0000`.

The profile selects these adapters by exact executable hash and branch. Main adapters remain in their original directories. Legacy native fallback remains disabled.

Fresh UE4SS headers generated on this executable preserve the layouts used by the adapters: Piece, ForgeMode, ForgeModeFrontend, BladeMesh, UWForgeMode, UWPieceInventoryEntry, SwordPartActor, SwordPartData, SwordPartSlot, AppliedSwordPart, WeaponDesignDefinition and PieceSaveData. The observed layout changes were PieceGameplayValueData and TutorialHandler, neither accessed by these adapters.

Reviewed call relationships include:

| Operation | Verified RVA / call relationship |
| --- | --- |
| Weak-object assignment | `0x14993C0`; object array reference resolves to `0x865E850` |
| Design deep copy | `0x45422A0`, called by the save-data loader at `0x45BBD5E` |
| Blade update | `0x458A1D0`; stock blade tick at `0x458BFE0` |
| Save data | `0x45A2F20`, called by the upload continuation at `0x4658816` |
| Hidden Forge reconstruction | `0x45B8D00`; Piece store remains at Forge offset `0x428` |
| Download callback | `0x4641BA0`; factory call `0x4641D59 → 0x45A2DD0`; enter-Forge call `0x4641DB5 → 0x45A7540` |
| Download factory | constructs Piece at `0x4592200`, loads save data at `0x45BBD40` |
| Held tree serialization | `0x45C9090`; stock call at `0x45C94F8`, with native contexts `0x83975A0` and `0x8397398` |
| Share callbacks | success call `0x4642134 → 0x45750C0`; failure calls `0x4642258` and `0x464228F → 0x4574FF0` |

Guards were regenerated from reviewed call sites, retaining the original instruction forms and object-layout checks. A final read-only PE comparison matched all 40 directly recorded `same(image + RVA, ...)` guards. Additional call opcodes and targets, patched-call restoration bytes, and Multi Blade guards were checked separately.

The native fixtures exercise the new download adapter's isolation/cancellation behavior and blade adapter preservation/rollback. Framework compatibility tests select this exact fingerprint, reject branch disagreement, and continue rejecting unknown native helper fallback. A standalone Lua-process check confirms that the new Multi Blade DLL rejects an unsupported executable.

Live initialization recognized the profile, loaded the new PCL adapter, and passed the Multi Blade native probe. The live log then confirmed Forge controls ready, blank sword reconstruction, tang generation with one section, lineup ready, and direct placement startup. A reflected field-name issue (`FRotator.pitch`, lowercase) was corrected throughout Multi Blade, and user coordinates now start at the initial blade center. External imports and uploads have not been exercised on this build.
