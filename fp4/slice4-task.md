# Fix Pass 4 — Slice 4 of 11: Section 4, rows 91–125 (UI Bugs & Layout)

You are building in the Demolition Day repo (this working directory, branch demolition-day-v24), running on a GitHub Actions runner. Slices 1, 2a, 2b, and 3 are committed and closed (rows 1–90). The context pack already contains BRIEF.md, balance.luau, GameCore.lua, the file map, and current GAME.md state — do not re-read those files.

1. Read `EMBER_TASK_FIXPASS4.md` Section 4 (rows 91–125) in full — HUD overlaps, banner/toast rules, contract tracking counters, inset handling, mobile controls, and the rest of the section exactly as written.
2. Implement rows 91–125.
3. Update `COVERAGE_FIXPASS4.md` rows 91–125 only: status (a)/(b)/(c) + concrete evidence per row.
4. Keep the gates green and PROVE it via run_command: StyLua check, Selene, the full Lune suite (`lune run tests/run_tests`), and a Rojo build. Add/extend Lune specs for the section's behaviors as the rows require. The toolchain is on PATH (rokit-installed).
5. Do NOT commit, push, open PRs, or publish — the workflow commits your working tree and the supervisor verifies. End with a short summary starting with TASK_DONE.
