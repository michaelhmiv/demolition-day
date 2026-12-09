# Demolition Day — Fix Pass 2 (v2.2 Master Comprehensive Change List)

**Builder:** Neon Medium (Antigravity, `gemini-4-neon-medium`), headless.
**Supervisor:** Jeff — git, CI, publish, SelfTest, coverage verification. You do NOT commit, push, publish, or run SelfTest; leave the tree clean at slice boundaries with GAME.md updated, and the supervisor handles the rest.
**Source of truth:** Michael's "Master Comprehensive Change List (v2.2)", pasted verbatim in the 🧱 Roblox room 2026-12-08 ~18:48 ET after playtesting the Fix Pass 1 build (place v9). It is reproduced below VERBATIM, numbered 1–55 in his order (his 10 sections preserved). BRIEF.md (v2.1) remains the contract underneath; where v2.2 and v2.1/Fix Pass 1 conflict, v2.2 wins. Where v2.2 and Michael's standing no-power-sales law conflict, the law wins and the row closes (b) with the conflict named.
**Repo state at start:** main `45c70ef` (Fix Pass 1 shipped as place v9, SelfTest 7/7). Work on branch `demolition-day-v22`.

## COVERAGE DISCIPLINE (binding — same as Fix Pass 1)

- `COVERAGE_FIXPASS2.md` holds exactly 55 rows, one per numbered item below, quoted verbatim.
- Every row closes ONLY as: **(a)** implemented + verified (name the evidence: file/module, test, SelfTest check, or render), **(b)** implemented with a stated deviation Michael must rule on, or **(c)** blocked, with evidence why. Update the coverage file AS YOU CLOSE ROWS — never in a batch at the end, never on your own say-so alone: the supervisor spot-verifies rows against the actual code each watchdog tick.
- No item may be silently dropped, merged away, or reinterpreted. If an item seems wrong or impossible, close it (c) with evidence — do not skip it.
- §10 row 55's assertions are part of THIS pass: the race SelfTest, landscape performance check, and HUD cleanliness check must exist and pass in CI/SelfTest before the pass can ship.
- Monetization rows (§9, row 51): wire every product/pass to placeholder IDs exactly as in v2.1 §8 — NEVER invent live product IDs. Creating the products in Creator Hub is Michael's manual step and remains a pre-Public gate.
- Audio: Michael's ruling on Fix Pass 1's six (b) audio rows is still open. Build v2.2's audio items on the existing AudioController with the same built-in placeholder sounds; do not treat the placeholders as final.
- Update GAME.md at every slice boundary: what changed, which coverage rows it closes, evidence pointers.

## THE LIST — VERBATIM (Michael, 2026-12-08)

## 1. Critical Bugs & Mobile UI Overlap Fixes

1. Kill the permanent sportfolio shattered a Core... banner — stop it from covering Fuel, Hull, Score, and Run Complete; convert server callouts into slim, non-blocking toasts below the HUD that auto-dismiss in ≤2.5s and only trigger on rare milestones.
2. Fix the CONTRACT COMPLETE! Contract (+0 R) bug — remove the placeholder green bar and unnamed Contract: 0/2 rows on Run Complete.
3. Fix the clipped 3rd contract row on RUN COMPLETE — use UIListLayout / UIPadding so contracts never collide with FLY AGAIN and HUB / UPGRADES (or cap run-end display to the 2 closest-to-completion contracts).
4. Respect GuiService:GetGuiInset() on all top-anchored UI — stop the Roblox topbar from covering the Fuel bar, ROCKET GARAGE — 4-TRACK UPGRADES, and NEW SERVER RECORD! banners.
5. Hide default Roblox mobile controls during flight — disable the default Jump button (which overlapped AIR-BRAKE) and default mobile Thumbstick (visible underneath your custom Steer Stick).
6. Fix text overflows and truncations — fix 129 R$ spilling outside 2x SERVER FRENZY, remove the truncated Cardboard Bottle Rocket / Active... subtitle from LAUNCH!, and fix the clipped Throttle Power card + stray circle overlapping BUY 30 R in the Garage.
7. Clamp off-screen FUEL CELL edge arrows to a safe middle-screen vertical band so they never collide with 2x CHAIN!, the Steer Stick, or the top HUD.
8. Fix SKIP (2s) on 1x EMERGENCY REFUEL? — brighten text/border for readability and ensure tapping immediately advances to Run Complete.

## 2. UI Visual Overhaul (From Dev Dashboard to Arcade Polish)

9. Adopt a bold arcade font hierarchy (FredokaOne / LuckiestGuy / Bangers for headers & numbers; GothamBold for body copy).
10. Add tactile depth to every button and card — vertical UIGradient sheen, 3D darker bottom bevel borders, soft drop shadows, and 2–3px dark UIStroke outlines on all floating HUD numbers.
11. Replace raw letter badges with custom PNG/SVG icons — replace the F circle, H circle, and yellow Score square with a gas can, shield, and Rubble/coin icon; add custom icons to THROTTLE, AIR-BRAKE, and every Garage upgrade row.
12. Add TweenService micro-animations — bouncy scale-down (0.94) on press, pop-in entrance + staggered stat rows + rolling odometer count-up on RUN COMPLETE, and elastic bounce/fire glow on the 5x CHAIN! badge.
13. Apply a consistent color-coded system — Orange (Engine/Fuel), Cyan (Hull/Shield), Red (Warhead/Chain), Green (Guidance/Buy/Launch), Purple (Robux/Premium).
14. Add a BlurEffect + dimmed backdrop behind full-screen modals (RUN COMPLETE, EMERGENCY REFUEL?, CONDEMN!) so live flight HUD elements don't clash behind them.
15. Declutter HUD utility toggles — tuck MUSIC ON, INV-Y, and a new Low/High Graphics Quality toggle (debris & shadows for older phones) into a compact Settings gear icon.
16. Integrate speed cleanly — remove the floating gray M1.5 • 106m/s pill and tuck live speed onto the THROTTLE button edge or beside the live distance counter.

## 3. 3D Social Hub, Prominent Leaderboards & Competition

17. Replace the opaque full-screen 2D Hub window with a live 3D Launch Bay — players stand in a bright 3D hub with minimal corner HUD buttons (GARAGE, SHOP, CONTRACTS, RACES, SPECTATE, LAUNCH!).
18. Display all 10 players' visibly morphed rockets on numbered 3D launch pads in the hub.
19. Build a physical 3D Leaderboard Plaza & Top-3 Podium right in front of hub spawn displaying the actual 3D Roblox avatars and evolved rockets of the #1, #2, and #3 players (Best Distance, Best Score, Course of the Day).
20. Add a live "Server King" crown & gold nameplate for the #1 player currently in the server.
21. Add a live Rival Distance Tracker during solo runs — a compact vertical pin on the right HUD edge showing the next hub player's record ahead (▲ @PlayerX — 280m); shattering their holographic canyon gate steals Server King live with a hub toast.
22. Add a Course of the Day 3D Archway & Golden Ghost — record the daily #1 run as a lightweight (time, position) waypoint array (~2–3 samples/sec) and render a translucent golden ghost rocket/ribbon to race against on Course of the Day.
23. Add a Co-op Server Demolition Meter above the launch bay (e.g., SERVER DESTRUCTION: 38,400 / 50,000 → FREE 5-MIN 2x RUBBLE FRENZY!) fed by all 10 players' runs.
24. Add a live Hub Jumbotron displaying active flyers, live distances, and chains with 1-tap SPECTATE to ride along on their third-person rocket camera.
25. Add physical 3D Rotating Cosmetic Pedestals in the hub with ProximityPrompts and a live ROTATES IN HH:MM:SS countdown timer, plus REDEEM CODE and DAILY REWARD streak access.

## 4. Shared-Course Multiplayer Races (2v2, Free-for-All & Parties)

26. Add a Party & Hub Race Pad system — players can form parties (up to 6) or step onto a hub Race Pad to queue for: Free-for-All (FFA): 2–6 racers on one seeded master course; highest individual score wins. 2v2 Team Demolition: Two teams of 2 sharing a combined team score. Build Mode Toggle: Quick-match defaults to Equalized Loaner Builds; Party hosts can toggle Open Builds (bring your own upgraded rocket).
27. Implement First-Hit Shared Destruction Claim — the server owns one authoritative course map per match; the first racer to damage/destroy a panel or Landmark Core claims the points/Rubble. On break, the server broadcasts a lightweight break event so all clients shatter it locally (capped at each client's 150-part budget) and immediately disable its hitbox so trailing racers fly cleanly through the hole.
28. Make Fuel & Shield Pickups Per-Player Instanced (Zero Starvation) — every floating Fuel Cell and Shield Cell tracks claims per UserId on the server, so the leader grabbing a cell never removes it for trailing racers. Destructible Fuel Tankers and Shield Depots pay destruction points to the first hitter and spawn a glowing per-player refill orb (~8s lifetime) at the wreck site so trailing racers can still refuel.
29. Keep racers non-colliding with clear race visuals — no rocket-to-rocket body-blocking; show color-coded trails (Red vs. Blue in 2v2; distinct colors in FFA), compact distance/rank nameplates (#1 • @Alex), and a slim top-right Live Standings Pill (1st: 4,210 | 2nd: 3,890).
30. Add Placement Bonuses & enforce monetization guardrails — award normal run Rubble + 1st/2nd/3rd or Winning Team bonus + Contract progress; strictly disable Emergency Refuel (Continue) in all Races.

## 5. Open-Air Landscape, Skybox & World Architecture

31. Remove the solid brown canyon box walls — keep the invisible soft-deflection flight corridor, and do not use a full-length glass tunnel (prevents mobile transparency overdraw lag).
32. Add a localized reactive boundary shimmer — fade in a sleek translucent hex-grid / wind-shear shimmer only on the patch of boundary within ~15 studs of the rocket when drifting off-course.
33. Build theme-matched open-air exterior landscapes: Suburbia: Low-poly green rolling hills, white fences, and a dense stylized forest / tree line flanking the corridor. Main Street / Downtown: Tall, simplified low-poly city skyline silhouettes with painted window strips rising outside the flight lane. Construction: Distant hillsides, silhouetted tower cranes, and highway overpasses.
34. Enforce strict scenery performance rules — all exterior scenery parts/meshes MUST be Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false; batch trees into low-poly multi-tree MeshPart clusters or lightweight 2.5D layered strips (~10–15 exterior instances per segment) recycled via object pooling.
35. Upgrade sky, atmosphere, and lighting — add a stylized cloud skybox, Atmosphere distance haze, warm directional shadows, smooth scale/fog fade-in on newly spawned far segments, and subtle ambient palette shifts per theme stretch.
36. Upgrade destructible architecture & road dressing — replace repetitive boxy stalls with varied multi-story towers, pitched-roof houses, cranes, warehouses, overhead bridges, and recognizable Landmark Cores (water towers on stilts, steel bank vaults, radar dishes); distinguish Glass/Wood/Stone/Steel with crisp textures; add road markings, crosswalks, sidewalks, streetlights, and parked cars along the canyon floor/edges.

## 6. Third-Person Camera, Rocket Model & World Clutter Cleanup

37. Fix the blinding white/yellow exhaust beam — replace it with a slim, tapered, semi-transparent thruster plume angled slightly away from the camera lens that scales dynamically with THROTTLE and shrinks on AIR-BRAKE.
38. Refine third-person chase camera framing — raise and pull back slightly, frame the rocket in the lower third of the screen for maximum forward visibility, add spring-damped turn lag, 5–8° camera banking (25–35° rocket roll), dynamic FOV zoom-out on throttle, and a 1-second launch ignition camera sweep.
39. Prevent exploding debris from blinding the camera — make broken panels turn semi-transparent or ignore camera occlusion within 12 studs of the lens, and tone down nose-front explosion white-out.
40. Upgrade rocket visuals & spatial aids — detail the starter Cardboard/Bottle Rocket (taped fins, painted nose, nozzle), project a subtle 3D aiming reticle/flight-path ring ~40 studs ahead, add a projected ground shadow/altitude ring on the road below, and display live damage states (white smoke <66% hull, sparks/dark smoke <33%, sputtering puffs <15% fuel).
41. Strip out prototype clutter — remove all neon-yellow building SelectionBox wireframes, eliminate giant overlapping WATER TANK CORE / CORE TARGET billboard text (replace with a tiny clean bullseye icon fading in within 180 studs), cap/offset floating damage popups so they don't stack dead-center, and replace the giant opaque yellow Distance Gate block with a thin, translucent holographic archway with crisp overhead text (PB • 1,531m) that shatters into holographic pixels on pass-through.

## 7. Pickups, Updrafts & Environmental Toys Clarity

42. Make every pickup unmistakable from 250+ studs away using a chunky bobbing 3D model + tall, thin vertical light-pillar beacon + distance-scaled icon badge: Fuel Cell: Neon-lime/orange Jerrycan + flame/fuel icon + vertical beacon. Shield Cell: Electric cyan Hex-Shield + shield icon + vertical beacon. Score Bonus: Spinning gold Star / Rubble Crate + gold sparkle beacon. Destructible Fuel Tanker / Shield Depot: Oversized cylindrical hazard tanker / capacitor crate with painted fuel/shield decals, pulsing base ring, and a visible refill burst flying into the rocket on break.
43. Overhaul Updrafts / Boost Columns — replace stacked flat cyan discs with vertical swirling wind ribbons (Beam helices) and animated rising chevron arrows (▲ ▲ ▲) that impart strong, readable vertical lift without burning fuel.
44. Clarify chain-reaction explosives — make propane/explosive hazards unmistakably distinct (bright red hazard barrels with explosion decals) with a crisp radial shockwave that collapses nearby panels at low hull cost.

## 8. Rocket Garage, Upgrades & Cosmetics Overhaul

45. Replace 2D placeholder art with live 3D ViewportFrames — kill the 2D colored circles on Cosmetic Pedestals and the 2D brown rectangle in the Garage; render spinning, interactive 3D rocket models, animated trail previews, and stylized Shatter FX previews.
46. Upgrade Garage UX — add live bolt-on particle flashes + chimes when buying track upgrades, visual 10-pip segmented level bars, a visual tier-behavior milestone bar (0/4 → 4/4), a BUY 1x / BUY MAX toggle, 4 readable stat pills with green +delta previews, a clean Loadout bar (2 free presets + paid Extra Slots), and a direct LAUNCH FROM GARAGE button.
47. Make Cosmetics genuinely worth buying — build real stylized Rocket Skins (brushed metal, neon racing stripes, glass canopies, hazard decals), layered Trails (plasma sparks, fire embers, translucent prismatic ribbons), custom stylized comic-book starburst Shatter FX PNGs (BOOM!, CRUNCH!, KABOOM!), Thruster/Launch Audio FX, a 1-tap Preview modal, and free milestone unlock skins alongside paid items.
48. Give CONDEMN! a dedicated prestige confirmation modal detailing resets, kept items, the +25% permanent multiplier, and a live preview of the Condemn aura.

## 9. Economy Balance, Run Pacing & Monetization

49. Fix the early core suicide-farming exploit — scale early-stretch Landmark Core base payouts way down (so a 7-second crash pays ~30–120 R matching 25–35 R early upgrades, never 21,000 R) and scale Core rewards smoothly by distance band and Destruction Chain.
50. Tune early hull cost, air-brake, and engine-out glide — lower early glass/wood hull penalties so starter runs hit the 45–90s sweet spot; add a 0.75s engine-out glide at 0% fuel for photo-finishes; make AIR-BRAKE noticeably stronger with a precision-aim feel.
51. Dynamically scale Contracts & Rubble Packs — scale Demolition Contract payouts and Robux Rubble Packs by current progression/CONDEMN tier so rewards never go stale.
52. Tighten monetization triggers & lineup (zero P2W / zero pets): 2x THIS RUN (25 R$): Show only on genuinely standout runs (new PB or >1.5x recent average), not every run. 2x Rubble Pass: 249 R$ (Launch Week: 149 R$). VIP Pass: 149 R$ (hub flair, daily bonus, VIP pad). Extra Build Loadout Slots: 119 R$. One-Time Starter Pack: 59 R$ (offered as a pulsing Hub HUD badge after Run 3–4: Hazard Stripe skin + Flame trail + 30m 2x Rubble + starter Rubble boost). Server-Wide 2x Rubble Frenzy: 129 R$ (15 min 2x for all 10 players + hub fireworks + banner). 1x Emergency Refuel (Continue): 25 R$ (max 1x/run, disabled on Course of the Day & Races, excluded from PBs/leaderboards). Cosmetics: Skins (49–299 R$), Trails (49–199 R$), Shatter FX (49–199 R$), Audio FX (29–79 R$), Scaled Rubble Packs (9–299 R$).

## 10. Controls, Juice & Added Acceptance Checks

53. Make the left STEER STICK floating/dynamic anywhere on the left half of the screen, with crisp pressed states on THROTTLE and AIR-BRAKE.
54. Add mobile haptics (HapticService) & kinesthetic juice — light tap on glass, heavy thud on stone/core, pulse on 15% fuel sputter; 20–30ms client-side micro-hitstop + impulse-scaled screen shake; pitch-ascending shatter SFX tied to 1x → 5x CHAIN!; non-blocking mid-run CONTRACT COMPLETE! slide-in toasts.
55. Add v2.2 CI & SelfTest Assertions: Shared Race SelfTest: Two player contexts on one seeded race → Player 1 breaks Panel A & grabs Fuel Slot 1 → assert Panel A pays Player 1 once and Player 2 zero → assert Fuel Slot 1 still refills Player 2 → assert Emergency Refuel rejected in Race mode → assert 2v2 team score sums cleanly. Landscape Performance Check: Assert all exterior scenery has CanCollide/CanTouch/CanQuery/CastShadow = false and stays within the per-segment exterior instance budget. HUD Cleanliness Check: Assert GetGuiInset() compliance, hidden default mobile Jump/Thumbstick in flight, ≤2.5s auto-dismiss on server banners without Fuel/Hull overlap, and zero Contract (+0 R) placeholder rows.

---

**Supervisor note on numbering:** Michael's list has 10 sections; the numbered rows above are his bullets in order (55 rows — row 55 is his §10 acceptance-checks bullet, which is a build requirement of this pass, not an optional extra). His §4 race modes, §9 price points, and §10 assertion details are carried inside their rows verbatim.
