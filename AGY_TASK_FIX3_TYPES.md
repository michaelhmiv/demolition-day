# AGY TASK — Fix Pass 3 narrow fix: luau-lsp type errors only

CI run 48225427334 (PR #10, commit 86a617b) now PASSES StyLua format, Selene lint (0 errors/0 warnings), persistence checklist, and Rojo sourcemap. It fails ONLY at "luau-lsp type check" with the 19 unique errors below. All later steps were skipped.

Job: fix these type errors with the smallest behavior-preserving changes. Rules:
- Do NOT change gameplay behavior, balance values, or public runtime behavior. Type annotations, export-type field additions, and correcting test-harness calls to the REAL existing APIs are in scope.
- Rows 247/248 gate: the v2.3 SelfTest checks (`checkV23Regressions`, `checkV23LayoutAndHubCleanliness` in DemolitionSelfTest.lua) MUST keep their assertion intent. Several errors are in those checks because they were written against APIs that do not exist (`balance.TRACK_LINES`, `DamageModel.computeImpactIntegrityCost`, `RocketStats.integrityRegenPerSec`, wrong `RunCore.createRun` argument list, a hand-built table missing RunSummary fields). Rewrite those call sites against the real APIs/fields that exist in the codebase — do not delete or weaken the assertions.
- `balance.luau` lines 970/980/990/1000: "Expected this to be exactly …" (full text truncated in CI log) — reproduce locally to see the full expected/got types and fix the literal/type mismatch at those table entries.
- `MetaSystem.lua:308/313`: `never?` compared with "trail"/"shatter_fx" — the value's type narrows to never; fix the typing at its source, not with a cast at the comparison if a correct annotation exists.
- `GameCore.lua:664/668`: result table type is missing `pbDistanceDelta` and `newMilestones` — extend the declared result type to match what the code actually sets/returns.
- Local gates before finishing: `stylua --check src tests` (NOTE: StyLua needs TWO write passes to converge on EffectsController.lua — run write twice, then check), `selene src tests` must be 0 errors AND 0 warnings (selene 0.33 exits 1 on warnings). luau-lsp needs the pinned Roblox type defs (CI downloads globalTypes.d.luau — see .github/workflows/ci.yml); run it locally if you can fetch them, otherwise state that in GAME.md.
- Do NOT commit/push/publish — supervisor does that. Append a short note to GAME.md listing each error and the fix applied.

## The 19 unique CI type errors (run 48225427334)

1. src/server/DemolitionSelfTest.lua(733,39): table literal not compatible with 'RunSummary' — missing fields 'bankedScorePickups', 'bestSingleStructurePayout', 'damageDealt', 'depotsDestroyed', 'elapsed', 'glassBroken', 'isFirstRun', 'nonQualifying', 'partsBroken', 'pickupsCollected', 'runId', 'seed', 'steelBroken', 'stoneBroken', 'tankerDropsCollected', 'usedEmergencyRefuel', 'woodBroken'
2. src/server/DemolitionSelfTest.lua(767,21): Key 'TRACK_LINES' not found in table 'balance'
3. src/server/DemolitionSelfTest.lua(772,20): Key 'computeImpactIntegrityCost' not found in table 'DamageModel'
4. src/server/DemolitionSelfTest.lua(773,23): Key 'integrityRegenPerSec' not found in table 'RocketStats'
5. src/server/DemolitionSelfTest.lua(780,5): Key 'integrityRegenPerSec' not found in table 'RocketStats'
6. src/server/DemolitionSelfTest.lua(786,38): Expected 'TrackLevels', got 'number'
7. src/server/DemolitionSelfTest.lua(786,44): Expected 'boolean', got 'TrackLevels'
8. src/server/DemolitionSelfTest.lua(786,73): Expected 'boolean', got 'number'
9. src/server/DemolitionSelfTest.lua(786,76): Argument count mismatch — 'RunCore.createRun' expects 5 arguments, 8 specified
10. src/server/DemolitionSelfTest.lua(791,21): Expected 'number', got FlightIntent table
11. src/server/DemolitionSelfTest.lua(791,81): Expected 'FlightIntent', got 'number'
12. src/shared/GameCore.lua(664,22): Key 'pbDistanceDelta' not found in result table type
13. src/shared/GameCore.lua(668,20): Key 'newMilestones' not found in result table type
14. src/shared/MetaSystem.lua(308,12): Type never? cannot be compared with "trail"
15. src/shared/MetaSystem.lua(313,12): Type never? cannot be compared with "shatter_fx"
16. src/shared/balance.luau(970,2): TypeError: Expected this to be exactly … (see full local repro)
17. src/shared/balance.luau(980,2): same
18. src/shared/balance.luau(990,2): same
19. src/shared/balance.luau(1000,2): same
