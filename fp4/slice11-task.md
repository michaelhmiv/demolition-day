# FP4 Slice 11 — rows 306–325 (§11 Pre-Publish QA, SelfTests, Performance & Launch Readiness)

You are Muse Ember 1.1 building Demolition Day Fix Pass 4 (v2.4) on branch demolition-day-v24. The context pack (fp4/CONTEXT_PACK.md) is already loaded in your system context.

## Your assignment
Implement rows **306–325** of `EMBER_TASK_FIXPASS4.md` (§11: Pre-Publish QA, SelfTests, Performance & Launch Readiness) — read those rows verbatim from that file and implement every one. This is the final slice of the pass.

## Pre-flagged rulings for this section (supervisor rulings — follow them, do not fight them)
- Row 306: implement the dev/SelfTest DataStore wipe MECHANISM + segregation check only. NEVER execute the wipe — it runs at the Public flip, not now. Mark (b) with that stated deviation.
- Rows 317–320: Creator Hub / Discovery clicks are Michael's manual steps — implement everything code-side (config, copy, description text in-repo), never invent live product IDs, and mark (b).
- Rows 322–323: device stress test + fresh-account blind playtest — build the performance budgets/assertions and playtest instrumentation that can be checked in code/Lune; the final verdict is a real device / real account. Mark (b) with that stated deviation.

## Rules
- Update `COVERAGE_FIXPASS4.md` rows 306–325 as you close them: status (a) implemented + verified with fresh evidence, (b) implemented with a stated deviation Michael must rule on, or (c) blocked with evidence. Never silently drop a row.
- Keep every gate green and prove it via run_command before finishing: `lune run tests/run_tests`, `stylua --check src tests`, `selene src`, `rojo build`. Add Lune spec coverage for the new behavior where the rows demand assertions (rows 307–316 are CI SelfTest assertions — implement them in the in-engine SelfTest and mirror them in Lune specs where the logic is shared).
- Never invent monetization product IDs (productId = 0 placeholders and clean "Coming Soon" states only).
- Never flip the experience Public. Never execute the DataStore wipe.
- Do not commit or push — the workflow commits your working tree when you finish.
- If you hit the request limit, stop cleanly: leave the tree in a state where gates pass on what is done, and mark unfinished coverage rows OPEN.
