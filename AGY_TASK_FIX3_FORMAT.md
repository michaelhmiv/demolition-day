# AGY TASK — Fix Pass 3 narrow fix: StyLua formatting only

CI run 48218477699 (PR #10, commit 383f1f2) failed ONLY at "StyLua format check" (stylua --check src tests). No logic/test failure was reached — later steps were skipped.

Job: run the project's pinned StyLua (via rokit toolchain, see rokit.toml / CI workflow) in WRITE mode over src and tests (`stylua src tests`), changing formatting ONLY — no behavior, data, or logic changes. Verify `stylua --check src tests` passes locally. Do NOT commit/push/publish — supervisor does that. Append a short note to GAME.md stating which files StyLua reformatted and the clean --check result.
