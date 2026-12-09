# Fix Pass 4 — Slice 3 CONTINUATION: Section 3, rows 56–90 (Races Overhaul)

You are building in the Demolition Day repo (this working directory, branch demolition-day-v24), running on a GitHub Actions runner. Slices 1, 2a, 2b are committed and closed. Slice 3 is PARTIALLY implemented and committed as a WIP checkpoint: `tests/v24_races.spec.lua` exists and the supervisor verified Lune 61 passed / 0 failed and StyLua green at the checkpoint — but COVERAGE rows 56–90 are still all OPEN, meaning the slice was never finished or accounted for. The context pack already contains BRIEF.md, balance.luau, GameCore.lua, the file map, and current GAME.md state — do not re-read those files.

1. Read `EMBER_TASK_FIXPASS4.md` Section 3 (rows 56–90) in full.
2. Audit what the WIP checkpoint already implements for those rows (use git log/git diff against the Slice 2b commit d6dcd7f if helpful, and read the races code + spec). Finish everything that is missing or incomplete — real AI rivals, the 1,498m cutoff fix, ranked podium, race pads/queue, equalized loaners, first-hit claims, instanced pickups, refuel disabled in races, and the rest of the section exactly as written.
3. Update `COVERAGE_FIXPASS4.md` rows 56–90 only: status (a)/(b)/(c) + concrete evidence per row.
4. Keep the gates green and PROVE it via run_command: StyLua check, Selene, luau-lsp strict if available, the full Lune suite (`lune run tests/run_tests`), and a Rojo build. The toolchain is on PATH (rokit-installed).
5. Do NOT commit, push, open PRs, or publish — the workflow commits your working tree and the supervisor verifies. End with a short summary starting with TASK_DONE.
