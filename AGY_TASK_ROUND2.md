# AGY TASK — Demolition Day iteration round 2: physics reaction fix

You built Demolition Day v1 (see GAME.md, BRIEF.md, AGY_TASK.md in this repo). The owner has now PLAYTESTED v3 on his phone. His verdict: "for a first round, it's pretty good" — with one headline defect that is this round's whole job:

## The defect (owner's words)

"The physics aren't very good — like I was shooting through glass, etc., and there was no reaction."

## Diagnose, then fix

Work out from the shipped code why a projectile can pass through glass with no reaction, and audit the whole collision/damage path while you're in there. Candidate causes to check (verify against the actual code, don't assume): glass panels non-collidable or in a collision group that doesn't interact with the projectile; damage keyed to a collision-impulse threshold that a low-mass glass panel never reaches (and nothing else catches the pass-through); hit detection listening on an event that doesn't fire for this part pairing; the projectile's own collision settings. Whatever the root cause(s):

1. **Every material must react distinctly and visibly when hit by a projectile at or above its tier:** glass shatters (breaks apart immediately, low threshold), wood cracks then breaks, stone resists and needs real impulse/mass. A projectile must NEVER silently pass through a structure part it should interact with — if it can't break it, it must visibly collide (deflect/stop/spark the crack state).
2. The reaction must be server-validated the same way payouts already are (BRIEF law: client-owned physics never mints currency — but the *visual* break must also trigger reliably; make the hit-detection path robust, e.g. swept/raycast-assisted hit registration along the projectile's path if contact events are the weak link).
3. Extend the test coverage: Lune specs for the damage-threshold table per material; a build_structure assertion that every structure part's collision settings actually interact with the projectile's collision group; if the SelfTest can assert the hit-registration path at logic level, add it — Luau Execution does not step physics, so do not fake a physics assertion there.

## Also this round: give yourself eyes (stills)

Last round produced no `ror` renders (no Vulkan ICD on this VM). This round, prepare a GitHub Actions render workflow (`.github/workflows/ror-render.yml`, mesa lavapipe, ror v0.22.0 pinned + checksum-verified, rur alongside — the proven recipe is in `~/workspace/ror-trial-cybercache/` and the scratch repo pattern) that renders the built place with NAMED cameras (hub overview, one lane close-up, a structure field pre-shot) and uploads the stills as artifacts. The supervisor (Jeff) will push, dispatch, and drop the artifacts into `renders/` in this repo; then LOOK at them and fix layout/scale/readability defects you can see. If the workflow can't be made ready, say exactly why in GAME.md — don't silently skip it again.

## Rules (unchanged)

- BRIEF.md rulings are law; scope is this fix + the render workflow. No new features.
- Run the full local gate suite (Rojo build, Lune, StyLua, Selene, luau-lsp strict) and keep GAME.md current: root cause(s) found, what changed, what you verified, and the new place version after the supervisor publishes. Your shell cannot git — leave the tree committed-ready.
- When the code is ready for publish, mark it clearly in GAME.md ("READY TO PUBLISH — round 2") and stop; the supervisor handles push/PR/CI/publish/SelfTest and will relaunch you if the SelfTest or renders surface new defects.
