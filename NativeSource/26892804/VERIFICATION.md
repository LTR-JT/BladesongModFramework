# Bleeding Edge 26892804 adapter audit

Exact executable SHA-256: `cb6a1687dd2c7c9c5ec8065baf7094f72b098200601f2348816975f384804eb7`.
PE SizeOfImage: `0x90B4000`. Profile selection requires hash and matching Steam branch.

Fresh UE4SS headers (2026-11-25) show `FAppliedSwordPart` growing from 0x120 to 0x130, with its transient row handle moving from 0xF8 to 0x100. Reload iteration and held-tree pending-flag iteration use the new stride. `FSwordPartData` gains RowName, LegacyArcLength and bIsAuthoredBent: early fields move by eight bytes, Blueprint and later fields by sixteen bytes. Catalogue metadata copies stop before the new container boundaries; socket setters use the new fields. Other adapter-accessed reflected layouts match build 26811434. The deformable mesh actor also grows, while its accessed reflected fields stay at the same offsets.

The offline executable audit matches 49 relocated guard patterns and verifies twelve direct call relationships. Ambiguous short prologues were resolved through PE unwind function ranges, member-write instructions, callers and RIP-relative references. The weak object array is 0x86628D0, weak assignment is 0x1499420. Guard regeneration permits relative call/RIP displacement changes; the held tree's larger stack frame was reviewed separately. Main and prior Bleeding Edge sources remain unchanged.

Native fixtures cover download isolation/cancellation, blade preservation/rollback, the new applied-part stride, and new socket row offsets. The Framework startup now defers Creative UI hook registration until identity is ready and leaves UI inactive on unknown profiles; the PCL runtime similarly stops before registering hooks on unknown builds.

Evidence: workspace `work/26892804-port/{Bladesong.hpp,layout-changes.json,relocation-map.json,relocated-guards.json,disassembly.txt}`. Live startup selected this profile and all three PCL native probes returned 1. The patched anchor row and socket checks also succeeded, and Creative mode stays open. Forge operations on this new build remain unverified. The separate assignment-card UI crash is under investigation. Do not describe external imports/uploads as tested.
