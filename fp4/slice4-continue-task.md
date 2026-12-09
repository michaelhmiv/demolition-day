# Fix Pass 4 — Slice 4 CONTINUATION (rows 91–125, UI Bugs & Layout)

You are building in the Demolition Day repo (this working directory, branch demolition-day-v24), running on a GitHub Actions runner. Slices 1, 2a, 2b, 3 are closed (rows 1–90). The first Slice 4 run (commit a3276c4) DIED mid-work on an upstream 429 rate-limit error and left PARTIAL work. Supervisor verification of a3276c4 (2026-12-09): Lune 62/62 pass, Selene clean, Rojo builds — but StyLua FAILS on the new file, there is NO Lune spec covering rows 91–125, and COVERAGE rows 91–125 are ALL still OPEN. Do not redo finished slices; finish Slice 4 only.

What the partial run left behind (audit it, keep what's correct, fix what's not):
- NEW `src/shared/UiLayout.lua` (~586 lines of layout constants/helpers). It is only partially wired in (via `src/client/ui/UiTheme.lua` for the row 111/112 corner/stroke tokens and press scale). A helper module alone does NOT close rows — each row's behavior must actually take effect in the real surfaces/controllers (HudController, HubSurface, ShopSurface, GarageSurface, RunEndSurface, FlightController, EffectsController, Settings UI, etc.).
- `src/client/AudioController.lua` was touched — audit whether it fully implements row 116 (separate SFX ON/OFF toggle) including the Settings wiring.

Your job, in order:
1. Read `EMBER_TASK_FIXPASS4.md` Section 4 (rows 91–125) in full and implement EVERY row in the real UI code, using/extending UiLayout where it genuinely helps.
2. Fix the StyLua failure: run `stylua src tests` (format mode) so `stylua --check src tests` passes clean — the current diff is in `src/shared/UiLayout.lua` (function signature wrapping, long lines, table formatting).
3. Add a Lune spec `tests/v24_ui_layout.spec.lua` asserting the testable behaviors of rows 91–125 (layout math, lane/toast non-overlap rules, settings state, sensitivity mapping, vignette/arrow thresholds, aspect-ratio layout checks per row 125, etc.) and register it in `tests/run_tests.lua` if that file enumerates specs. The suite must grow beyond 62 tests and stay 100% green.
4. Update `COVERAGE_FIXPASS4.md` rows 91–125 only: status (a)/(b)/(c) + concrete evidence per row. No row stays OPEN.
5. Keep ALL gates green and PROVE it via run_command: `stylua --check src tests`, `selene src`, `lune run tests/run_tests`, `rojo build`. The toolchain is on PATH (rokit-installed).
6. Do NOT commit, push, open PRs, or publish — the workflow commits your working tree and the supervisor verifies. Never invent product IDs. End with a short summary starting with TASK_DONE.
