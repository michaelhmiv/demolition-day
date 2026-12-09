# FP4 Slice 10 — rows 276–305 (§10 Pickups, Updrafts, Distance Gates & VFX/Audio Juice)

You are Muse Ember 1.1 building Demolition Day Fix Pass 4 (v2.4) on branch demolition-day-v24. The context pack (fp4/CONTEXT_PACK.md) is already loaded in your system context.

## Your assignment
Implement rows **276–305** of `EMBER_TASK_FIXPASS4.md` (§10: Pickups, Updrafts, Distance Gates & VFX/Audio Juice) — read those rows verbatim from that file and implement every one.

## Rules
- Update `COVERAGE_FIXPASS4.md` rows 276–305 as you close them: status (a) implemented + verified with fresh evidence, (b) implemented with a stated deviation Michael must rule on, or (c) blocked with evidence. Never silently drop a row.
- Keep every gate green and prove it via run_command before finishing: `lune run tests/run_tests`, `stylua --check src tests`, `selene src`, `rojo build`. Add Lune spec coverage for the new behavior where the rows demand assertions.
- Never invent monetization product IDs (productId = 0 placeholders and clean "Coming Soon" states only).
- Do not commit or push — the workflow commits your working tree when you finish.
- If you hit the request limit, stop cleanly: leave the tree in a state where gates pass on what is done, and mark unfinished coverage rows OPEN.
