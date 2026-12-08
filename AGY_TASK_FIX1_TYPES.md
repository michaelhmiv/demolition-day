# AGY TASK — Fix Pass 1, CI type-fix round (PR #7, run 48178681556)

You are the builder (Neon Medium, Antigravity) on branch demolition-day-fixpass1.
Fix ONLY the luau-lsp strict TypeErrors below, at the source. Do not touch other
behavior, do not loosen strict mode, no `:: any` casts.

## Diagnosis (supervisor, from CI run 48178681556)

StyLua, Selene, persistence checklist and Rojo sourcemap all PASS. luau-lsp fails:
`TrackSystem.computeMorph` returns a `MorphDescriptor` (src/shared/TrackSystem.lua)
with fields: chassisTier, chassisName, engineNozzleCount, engineTankScale,
hullArmorPlates, hullNoseReinforced, warheadTipScale, warheadPayloadFins,
warheadGlowIntensity, guidanceStabilizers, guidanceVectorVanes.

Fix Pass 1 code in `src/server/FieldBuilder.lua` (buildRocketMorphModel) and
`src/client/RocketVisuals.lua` reads four fields that DO NOT EXIST on that type —
at runtime they are nil, so this is a real crash bug (arithmetic/loops on nil),
not just a type nit. Rename the reads to the existing descriptor fields:
- `warheadNoseScale` -> `warheadTipScale`
- `engineNozzles` -> `engineNozzleCount`
- `armorPlates` -> `hullArmorPlates`
- `guidanceFins` -> `guidanceStabilizers`

Check the whole `src/` tree for any other reads of those four wrong names and fix
them all. If any other TypeErrors appear in the CI log pattern (same run), fix those
at the source too.

## Done criteria
- `grep -rn "warheadNoseScale\|engineNozzles\|\.armorPlates\|guidanceFins" src/` returns nothing (careful: `warheadPayloadFins` is a real field, do not rename it).
- Add a short note to GAME.md under a "Builder Type-Fix Note" heading stating what you changed.
- Leave the tree uncommitted; the supervisor commits, pushes and watches CI.
- Tools note: pinned StyLua 2.6.0 and Selene 0.33.0 now exist at ~/.cache/roblox-tools/ (tools-bin symlinks resolve); run both over src/tests after your edits and keep them clean.
