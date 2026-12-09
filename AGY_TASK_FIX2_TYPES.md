# AGY TASK — Fix Pass 2, CI type-fix round (PR #9, run 48196886464)

You are the builder (Neon Medium, Antigravity) on branch demolition-day-v22.
Fix ONLY the luau-lsp strict TypeErrors below, at the source. Do not change
other behavior, do not loosen strict mode, no `:: any` casts, do not edit the
SelfTest assertions to make them pass — fix the code they exercise.

## Diagnosis (supervisor, from CI run 48196886464)

StyLua and Selene PASS. luau-lsp fails — all errors are in Fix Pass 2's new
code, and several are real runtime bugs (nil reads / wrong APIs), not nits:

### 1. src/shared/RaceCore.lua — invented APIs that do not exist
- Line 159: `TrackSystem.cotdLoanerLevels()` does not exist. Real API:
  `TrackSystem.getPresetBuild("cotd_loaner")` returns the loaner TrackLevels
  (see TrackSystem.lua ~line 349). Use it.
- Line 169: `RunCore.create({...})` does not exist. Real API is positional:
  `RunCore.createRun(runId, seed, levels, isFirstRun, isCotD): RunState`
  (RunCore.lua line 197). Note createRun already applies the CotD loaner
  preset itself when isCotD=true and sets isLoaner=isCotD. Call it with the
  racer's idx/seed/effective levels; for open-builds racers pass their own
  levels with isCotD=false, for loaner racers pass isCotD=true.
- Lines 226/288: types `CanyonGenerator.PartSpec` / `CanyonGenerator.PickupSlot`
  do not exist. Real exported types: `CanyonGenerator.FieldPartSpec` and
  `CanyonGenerator.PickupSlotSpec` (CanyonGenerator.lua lines 36–52;
  SegmentPlan.parts is { FieldPartSpec }, pickups is { PickupSlotSpec }).
- Lines 316/322/326: `balance.PICKUPS.FUEL_REFILL_FRACTION`,
  `SHIELD_REFILL_FRACTION`, `SCORE_BONUS_RUBBLE` do not exist. Real PICKUPS
  table (balance.luau line 211) holds absolute restore values, and each
  PickupSlotSpec already carries a precomputed `value` field (set from those
  base values × scarcity in CanyonGenerator). In claimPickup, apply
  `slot.value` directly: fuel → run.fuel += slot.value (clamp to maxFuel),
  shield → run.integrity += slot.value (clamp to maxIntegrity),
  score → applied = slot.value (keep the existing score/rubble accounting
  shape). The SelfTest only requires applied > 0 and per-player instancing —
  preserve the per-player claim map exactly as-is.

### 2. src/shared/GameCore.lua — ServerCallout kind union too narrow
- Lines 432/613 construct callouts with kind "server_king" and "coop_frenzy",
  but the exported type (line 41) is
  `kind: "core_shatter" | "server_record" | "frenzy_activated"`.
  These are intended new v2.2 callout kinds (see the comment at line 316
  listing Server King / Frenzy as reserved callouts). Extend the union to
  include "server_king" and "coop_frenzy". Do not rename the call sites.

### 3. src/client/ui/HubSurface.lua line ~588 — string.upper arg mismatch
- `string.upper(string.gsub(codeInput.Text, "%s+", ""))` — gsub returns two
  values and Luau expands them into upper's arguments. Wrap the gsub call in
  parentheses to truncate to one value:
  `string.upper((string.gsub(codeInput.Text, "%s+", "")))`.
  Check src/ for any other `string.upper(string.gsub(` / similar multi-return
  expansion patterns and fix them the same way.

## Done criteria
- No remaining references to: cotdLoanerLevels, RunCore.create( (the table
  form), PartSpec (bare, other than FieldPartSpec), PickupSlot (bare, other
  than PickupSlotSpec), FUEL_REFILL_FRACTION, SHIELD_REFILL_FRACTION,
  SCORE_BONUS_RUBBLE.
- Pinned StyLua 2.6.0 --check and Selene 0.33.0 clean over src/ and tests/
  (tools at ~/.cache/roblox-tools/).
- If luau-lsp is available locally, run it; otherwise state so in your note.
- Add a short note to GAME.md under a "Builder Type-Fix Note — Fix Pass 2"
  heading stating what you changed.
- Leave the tree uncommitted; the supervisor commits, pushes and watches CI.
