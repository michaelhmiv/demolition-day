# roblox-pipeline

Template repository for the Roblox category of the autonomous game loop
(design: `~/workspace/loop-framework/roblox-loop-design.md` in Jeff's
workspace). It contains **pipeline infrastructure only — no game**. A game is
built only after Michael approves a game brief; each game gets its own repo
spawned from this template.

## Layout

```
default.project.json   Rojo project: maps src/ into the DataModel
rokit.toml             Pinned toolchain (Rojo, Wally, StyLua, Selene, luau-lsp, Lune)
.luaurc                Luau config: strict mode, type errors are errors
stylua.toml            StyLua formatting rules
selene.toml            Selene lint config (Roblox std, pinned — see roblox.yml)
wally.toml             Wally package manifest (dependency-free skeleton)
roblox.yml             Generated Roblox standard library for Selene (committed;
                       refresh with `selene generate-roblox-std`)
src/
  shared/              ReplicatedStorage/Shared — modules both sides can require
    Version.lua        Skeleton module (also exercised by the Lune tests)
    SelfTest.lua       TEST-ONLY in-engine self-test harness: RunAll()
                       for live test-place servers (attribute-gated),
                       RunSuite() returning { passed, failed, failures }
                       for the CI Luau Execution task
  server/              ServerScriptService/Server
    ServerBootstrap.server.lua   Bootstrap: starts ProfileStore, runs
                                 SelfTest checks on test places
    Data/                        Persistence skeleton (see "Persistence" below)
      ProfileCore.lua            Pure logic: session lease, claim/save
                                 decisions, schema migration, sanitizing
      ProfileStore.lua           Engine wrapper: DataStoreService, retry,
                                 load/save lifecycle, BindToClose, autosave
      ProfileRoundTripSelfTest.lua   TEST-ONLY round-trip check
                                 (prepared-not-run until a test universe exists)
  client/              StarterPlayerScripts/Client
    ClientBootstrap.client.lua   Placeholder bootstrap
tests/
  run_tests.lua        Lune test runner (exit code gates CI)
  smoke.spec.lua       Smoke spec: harness sanity + requires a real src module
  profile_core.spec.lua   Specs for ProfileCore's pure persistence logic
  build_structure.lua  Lune deserializePlace assertions over build.rbxl
                       (SelfTest module present; required instances and
                       declared remotes exist) — runs after the Rojo build
ci/
  run-selftest.lua     Luau Execution task script: drives the build's
                       SelfTest module and returns its summary table
.github/workflows/
  ci.yml               The gate pipeline (below)
SETUP.md               Researched platform facts + Michael's one-time step list
```

## The CI gates (`.github/workflows/ci.yml`)

Every push to `main` and every pull request runs, in order:

1. **StyLua format check** — `stylua --check src tests`
2. **Selene lint** — `selene src tests` (Roblox std, pinned via `roblox.yml`)
3. **Persistence checklist** — if `DataStoreService` is used anywhere in
   `src/`, a `BindToClose` handler must exist; every `:SetAsync(` call
   needs an adjacent `-- reason: ...` comment (blind writes on profile
   keys race other servers, so they must justify themselves in writing)
4. **luau-lsp type check** — Rojo sourcemap + Roblox definitions pinned to
   the luau-lsp 1.70.1 release; strict mode, type errors fail the build
5. **Lune unit tests** — `lune run tests/run_tests`
6. **Rojo build** — produces `build.rbxl` (uploaded as a workflow artifact),
   followed by **build-structure assertions**: Lune `deserializePlace` over
   the built file checks the SelfTest module is present at its contract
   path, the template's required instances exist with the expected classes,
   and every remote declared in `tests/build_structure.lua` exists
7. **Open Cloud publish** — pushes `build.rbxl` to the configured place via
   the Roblox Open Cloud API. **Skips cleanly (success)** until the
   `ROBLOX_API_KEY` secret and `ROBLOX_UNIVERSE_ID` / `ROBLOX_PLACE_ID`
   variables exist — see SETUP.md. Never runs on pull requests.
8. **SelfTest in-engine** — a separate `selftest` job runs the build's
   SelfTest suite inside a real server of the TEST place via Luau
   Execution; see the next section. **Skips cleanly (success)** until the
   API key and test-universe variables exist.

A red gate blocks publish. No gate may be weakened to get to green; fix the
code or the config, not the check.

## In-engine SelfTest (Luau Execution)

Stage 2 of the category loop runs the game's SelfTest harness inside a
real Roblox server, from CI, with no Studio anywhere: Roblox's Open
Cloud **Luau Execution** API (the pattern is Roblox's own
place-ci-cd-demo; the driver is hand-rolled curl/jq in the workflow).

The `selftest` job (`.github/workflows/ci.yml`), after the gates job:

1. Rojo-builds `build.rbxl`.
2. Uploads it as a **Saved version of the TEST place** (place versions
   API, `versionType=Saved`).
3. Creates a **version-pinned Luau Execution task** whose script is
   `ci/run-selftest.lua`. The script registers the server-side checks
   (a task session does not auto-run the place's scripts), requires the
   build's SelfTest module, and returns its summary.
4. Polls the task to a terminal state, fetches its logs, and attaches
   results + logs as the `selftest-results` artifact.
5. **Fails** unless the task state is COMPLETE and the summary's
   `failed` is 0.

The contract (defined in `src/shared/SelfTest.lua`):

- `SelfTest.RunSuite()` returns `{ passed, failed, failures }` — counts
  plus one "name: detail" string per failure.
- The harness `error()`s on its own breakage (no checks registered,
  none ran, malformed summary), so a broken harness ends the task
  FAILED — it can never read as a pass.
- Checks are ModuleScript-driven: no boot side-effects, no Player /
  client / physics assumptions; assertions are server-module calls
  with asserted outcomes.

**The TEST universe requirement — read this before enabling the job.**
A Luau Execution task's DataStore access is *real* for the universe it
runs in, and writes persist after the task ends. The job therefore only
ever targets a dedicated **test universe + test place** — never the
publish place, never a live universe. Configuration (repo Settings →
Secrets and variables → Actions):

- Secret `ROBLOX_API_KEY` — the Open Cloud key, with **both** scopes:
  `universe-places:write` (upload) and
  `universe.place.luau-execution-session:write` (task create/read).
  The key's IP allowlist must be open (`0.0.0.0/0`) — GitHub runner IPs
  are dynamic.
- Variables `ROBLOX_TEST_UNIVERSE_ID`, `ROBLOX_TEST_PLACE_ID` — the
  test universe and its place (variable names follow Roblox's demo).

Until all three exist, the job **skips cleanly** (success), exactly
like the publish step. One task runs per CI run; a task is hard-capped
at 5 minutes by Roblox.

## Persistence (`src/server/Data`)

Player-data persistence ships in the template, built on the session-lease
pattern from the `roblox-datastores` skill. Two modules, split by
testability:

- **`ProfileCore`** — pure logic, no engine services: the lease math
  (acquire / refresh / steal-after-expiry), the claim and save decisions,
  schema migration, and save-payload sanitizing. Because it is pure, the
  whole decision surface runs under Lune in CI
  (`tests/profile_core.spec.lua`).
- **`ProfileStore`** — the thin engine wrapper: the `DataStoreService`
  handle, a per-server session GUID, retry with exponential backoff and
  jitter around every call, and the lifecycle wiring — load on join,
  save on leave, save everyone in `BindToClose`, autosave every 120 s.

How it behaves:

- One key per player, `"Player_" .. UserId`, in the `PlayerData` store.
  The stored record is `{ schema, lock, data }`; the lock is a lease
  (600 s) stamped by the owning server, so two servers can never write
  the same profile at once, and a crashed server's lease expires instead
  of locking the player out forever.
- All writes go through `UpdateAsync` with the ownership check inside the
  callback — a server that lost its lease cancels its write rather than
  overwriting newer progress with a stale snapshot. There is no
  `SetAsync` on profile keys (the CI persistence checklist enforces the
  stated-reason rule for any `SetAsync` anywhere).
- A failed load marks the session not-loaded and refuses all saves for
  it, so defaults can never overwrite real data. If a *live* foreign
  session owns the profile (teleport / fast-rejoin race), the joining
  player is kicked with an explanation instead of risking a second
  writer.

How a game repo uses it:

1. The server bootstrap already calls `ProfileStore.start()` — nothing
   to wire.
2. Read and mutate the live profile table:
   `local data = ProfileStore.getSessionData(player)` (nil until the
   load lands; check the player's `DataLoaded` attribute). Mutations are
   picked up by the autosave, the leave save, and the shutdown save —
   never save by hand on every change (that way lies throttling).
3. Change the default profile shape in `ProfileCore.defaultData()`.

### Bumping the profile schema

1. Increment `ProfileCore.CURRENT_SCHEMA`.
2. Add a migration step to the `migrations` table in `ProfileCore`,
   keyed by the version it migrates **from**; it receives the old data
   table and returns the new one. (A stored value with no wrapper at all
   is schema 0 — the legacy bare-table shape.)
3. Add a Lune spec covering the new migration (old values preserved,
   new fields filled) — migrations run on live player data at claim
   time, so an untested migration is an unforced error.
4. Old records migrate forward automatically the next time their owner
   claims the key; the migrated record is written back in the same
   `UpdateAsync` as the claim.

The in-engine round-trip (claim → mutate → save → reload) is asserted by
`ProfileRoundTripSelfTest`, registered with the SelfTest harness by the
bootstrap on a live test-place server, or by the Luau Execution task
script in CI (see "In-engine SelfTest" above). It is
**prepared-not-run**: no real test universe exists yet, so it has never
executed in-engine; its first run is the CI `selftest` job once the test
universe and API key are configured.

## Spawning a game repo from this template

1. On GitHub: **Use this template → Create a new repository** under
   `michaelhmiv`, named for the game.
2. Rename the project: `name` in `default.project.json`, and the package
   `name` in `wally.toml`.
3. Create the game's two places (test + live) under the owning group in the
   Creator Dashboard — SETUP.md has the click path. The loop publishes to
   the **test** place freely; the **live** place is published only after a
   delivery-gate pass, by workflow dispatch, never automatically.
4. In the game repo's Settings: add the `ROBLOX_API_KEY` secret (the key
   from SETUP.md step 5, scoped to that game's experience) and the
   `ROBLOX_UNIVERSE_ID` / `ROBLOX_PLACE_ID` variables **of the test place**.
5. Write the game brief (Michael approves it) before any game code lands.
6. First push runs the full gate pipeline; publish activates automatically
   once step 4 is in place.

## Local development

Requires [Rokit](https://github.com/rojo-rbx/rokit) (the CI action installs
v1.2.0; any recent Rokit works locally):

```sh
rokit install            # installs the pinned tools from rokit.toml
stylua --check src tests # format gate
selene src tests         # lint gate
rojo sourcemap default.project.json --output sourcemap.json
luau-lsp analyze --sourcemap sourcemap.json \
  --definitions @roblox=globalTypes.d.luau --platform roblox src
lune run tests/run_tests # unit tests
rojo build default.project.json --output build.rbxl
lune run tests/build_structure # structural assertions over the build
```

`globalTypes.d.luau` is the Roblox definitions file from the luau-lsp
release matching the pinned version (CI downloads it; it is gitignored).

Roblox Studio is **never** a build step in this pipeline. Everything ships
as code through Rojo + Open Cloud; Studio (or a phone) is only for human
playtesting at the delivery gate.
