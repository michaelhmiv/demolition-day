# Demolition Day — Fix Pass 3 (v2.3): Michael's 250-Item Frame-by-Frame Audit

**Builder:** Neon Medium (Antigravity, `gemini-4-neon-medium`), headless.
**Supervisor:** Jeff — git, CI, publish, SelfTest, coverage verification. You do NOT commit, push, publish, or run SelfTest; leave the tree clean at slice boundaries with GAME.md updated, and the supervisor handles the rest.
**Source of truth:** Michael's frame-by-frame audit of his 4-minute recording (video_1.mp4) of the v2.2 build (place v10), pasted verbatim in the 🧱 Roblox room 2026-12-08 ~21:15 ET with the instruction "Fix all of this." Reproduced below VERBATIM, numbered 1–250 in his order (his 10 categories preserved). BRIEF.md (v2.1) + the v2.2 list remain the contract underneath; where this audit conflicts with earlier text, THIS audit wins. Where it conflicts with Michael's standing no-power-sales law, the law wins and the row closes (b) with the conflict named.
**Repo state at start:** main `e5d6c38` (Fix Pass 2 shipped as place v10, SelfTest 10/10). Work on branch `demolition-day-v23`.

## COVERAGE DISCIPLINE (binding — same as Fix Passes 1–2)

- `COVERAGE_FIXPASS3.md` holds exactly 250 rows, one per numbered item below, quoted verbatim.
- Every row closes ONLY as: **(a)** implemented + verified (name the evidence: file/module, test, SelfTest check, or render), **(b)** implemented with a stated deviation Michael must rule on, or **(c)** blocked, with evidence why. Update the coverage file AS YOU CLOSE ROWS — never in a batch at the end; the supervisor spot-verifies rows against the actual code each watchdog tick.
- No item may be silently dropped, merged away, or reinterpreted. If an item seems wrong or impossible, close it (c) with evidence — do not skip it.
- **Sequencing:** Michael's own "Top 8 Fix Today Priorities" (reproduced at the end of this file) is the priority order where sensible: broken systems first (contracts, hull balance, chain decay, BUY MAX), then the mobile UI bugs, hub cleanup, rocket/camera, shop previews, cracks/bullseyes, landscape, pickups.
- Row 247's four regression assertions and row 248's layout checks are part of THIS pass and must pass in CI/SelfTest before ship. Row 249 (low-end Android FPS) cannot be device-verified headlessly — implement the perf budgets/assertions and close it (b) with the device-verification caveat stated. Row 250's icon/thumbnail renders are deliverables of this pass (use ror with named cameras against the real build).
- Monetization: creating products/passes in Creator Hub is Michael's manual step — NEVER invent live product IDs. Rows 8/239: replace every developer-error/Stage-5 toast with a clean "Coming Soon" state and keep MarketplaceService prompts wired to the placeholder config; row 239 closes (b) naming that split (code side done, ID creation is his).
- Row 246 (DataStore wipe/segregation verification) is a verification row: prove SelfTest/dev-test data cannot leak into live leaderboards (key segregation evidence) and close with that evidence.
- Audio/icons: Michael's rulings on earlier placeholder deviations (FP1 audio #85–90; FP2 rows 11/47) are still open. Build on the existing placeholders; do not treat them as final.
- Update GAME.md at every slice boundary: what changed, which coverage rows it closes, evidence pointers.

## THE LIST — VERBATIM (Michael, 2026-12-08)

## 1. Critical Bugs, Broken Systems & Overlap Fixes (1–25)

1. Fix broken Demolition Contract tracking — at 3:48, all 3 contracts (Destroy 2 Fuel Tankers, Destroy 2 High-Value Cores, Detonate 2 Propane Depots) still read 0/2 immediately after a 7,490m run where you smashed dozens of cores and tankers.
2. Fix the invincible Hull bug — from 1:31 to 3:05, you smash through dozens of stone/steel towers over 7,490m and your HULL never drops below 97% (ending at 100%). Nano-Hull Patch + Reactive Shell + Armor completely breaks the survival half of the loop.
3. Hide the default Roblox mobile Jump button everywhere it overlaps UI — it sits directly over BUY 35 R / MAX 99 R in the Garage (0:02–1:28, 3:14–3:31), over 129 R$ / 5m left in the Hub (0:08–0:31, 3:34), and over 49 R$ in the Cosmetic Shop (3:37–3:45).
4. Fix the Settings gear (⚙) overlapping the Rubble payout text in flight — from 1:48 to 3:05, ⚙ covers the right side of +21,030 R / +22,863 R inside the top-right Score pill.
5. Fix the Tier Milestone counter math bug in the Garage — the denominator jumps erratically from (0/4) to (7/12) (0:45), (10/12) (1:00), and (9/12) (1:20) before snapping back to (4/4) when maxed.
6. Fix frozen Garage stat pills — SPEED: 56 and SPLASH: 0.0 never update in the left panel even after upgrading Engine, Warhead, and Guidance from Tier 0 to Tier 4 (0:34–3:31).
7. Fix the raw Upgrade failed: rate_limited error banner (1:11) — replace developer error strings with silent client-side debounce or queued batching when tapping upgrades rapidly.
8. Remove raw developer placeholder toasts on Robux buttons (3:22–3:31, 3:45) — Creator Hub Product ID pending Stage 5 setup. stays stuck on screen for ~10 seconds covering the tabs; replace with a clean "Coming Soon" state or wire real test IDs.
9. Fix the truncated Distance Gate banner — at 1:54, the floating gate text clips on both ends to read R BEST — 19.
10. Fix CRUNCH! text clipping off the top edge of the screen (1:45, 1:57) and stacking into garbled text (CRUNCH!UNCH! at 2:28, CCRUNCH! at 2:40).
11. Fix the missing Confirm/Cancel buttons on CONDEMN! (3:57) — there is no visible CONDEMN NOW or CANCEL button on the confirmation modal (only the top-right CLOSE button).
12. Fix the missing Daily Course section in DEMOLITION CONTRACTS & DAILY COURSE (3:48) — the header promises Daily Course info, but the modal only shows 3 contracts and a blank bottom half.
13. Fix the clipped bottom card (FLAME TRAIL) in the Cosmetic Shop (3:37–3:45) — Flight Trail (Cosmetic) is cut in half by the frame bottom.
14. Fix the 5X CHAIN! timer never draining — from 1:40 to 3:05 (85 straight seconds), the chain bar stays pinned at 100% full even during empty stretches.
15. Fix missing Low-Fuel directional arrows — even as fuel drops from 35% to 0% (2:37–3:05), zero off-screen FUEL CELL chevrons appear to guide the player.
16. Fix PodiumAvatar debug nameplate (0:20–0:28) — replace the placeholder rig and raw instance name with the actual #1 player's HumanoidDescription avatar and display name.
17. Fix the blinding neon-yellow slab covering the player's head (SERVER KING) (0:08–0:31, 3:34) — replace the over-bloomed yellow block with a modeled, properly scaled gold crown positioned cleanly above the hair/hat.
18. Fix missing Demolition Contracts progress on RUN COMPLETE (0:00, 3:11) — show the 2 closest-to-completion contracts on the run-end screen so players immediately see their progress.
19. Fix 1.LOADOUT 1 and 2.LOADOUT 2 missing spaces in the Garage (0:02–3:31) — format cleanly as 1 • LOADOUT 1 or BUILD 1.
20. Fix 2x SERVER FRENZY 15m 129 R$ text overflow (0:08–0:31) — 129 R$ collides with the button's bottom border and the jump icon.
21. Fix Daily Pedestal #2 and #3 being completely empty (0:11–0:17) — they are flat yellow squares on the floor with no 3D cosmetic models on top of them.
22. Fix PREVIEW button in Cosmetic Shop (3:37–3:45) — tapping Preview must open a real 3D animated preview modal rather than doing nothing or throwing a Stage 5 toast.
23. Fix the floating Settings gear (⚙) sitting outside the RUN COMPLETE modal (0:00, 3:11) — hide background HUD buttons while full-screen modals are open.
24. Fix RUN COMPLETE / EMERGENCY REFUEL? backdrop transparency (3:08) — the flight HUD (FUEL 0%, 5X CHAIN!, THROTTLE, AIR-BRAKE) stays fully opaque behind the Refuel popup; fade/hide the flight HUD when the modal opens.
25. Ensure BUY MAX never triggers server rate-limit errors (1:11) — send a single BuyTrackMax remote call instead of firing 10 sequential single-buy requests.

## 2. 3D Social Hub, Podium & Signage Overhaul (26–50)

26. Replace the midnight-black Hub void with bright daytime lighting — right now (0:08–0:31) the hub feels like an unlit empty baseplate; give it a warm sunlit outdoor demolition-yard / launch-complex atmosphere.
27. Eliminate the 3D floating text wall collision (0:08–0:31, 3:34) — PAD 04/05/06/07, COURSE OF THE DAY, BEST DISTANCE, SCORE, OPEN SLOT, RACE PAD, and JUMBOTRON all bleed through each other; switch world signs from AlwaysOnTop BillboardGuis to physical SurfaceGuis mounted on solid signboards with strict MaxDistance.
28. Build actual 3D Launch Pads (PAD 01–PAD 10) — instead of floating blue text on a bare floor (0:17–0:31), model concrete blast pads with yellow hazard rings, steel gantry arms, and pad numbers painted flat on the tarmac.
29. Render every player's actual evolved rocket on their Hub pad — currently every pad is empty; players should see their own (and friends') visibly morphed rockets sitting upright on the launch pads.
30. Replace the giant black angled wedge in the hub (0:08, 0:28) — build a proper Jumbotron truss tower with a framed LED bezel, support legs, and clean screen margins.
31. Upgrade the Top-3 Leaderboard Plaza (0:20–0:28) — build a tiered 1st/2nd/3rd stone-and-gold podium with crisp SurfaceGui plaques on the front face of each step instead of floating text obscuring the avatars.
32. Display the #1 player's actual Roblox avatar + hovering rocket on the podium — remove the blocky gray dummy.
33. Separate the Hub into clear, well-spaced zones — put Launch Pads in a semicircle facing the canyon overlook, Leaderboard Plaza straight ahead of spawn, Cosmetic Pedestals to the left, and Race/Daily Course Archways to the right so nothing overlaps visually.
34. Add a dramatic Canyon Overlook glass railing in the hub — let players look out over the canyon and watch animated rockets blasting off into the distance.
35. Build a real 3D COURSE OF THE DAY glowing archway (currently just floating yellow text at 0:11–0:17) with today's #1 score, your daily best, and a live countdown timer on its lintel.
36. Build a real 3D RACE PAD (FFA / 2v2) queuing platform (currently floating text over dark floor at 0:20) with a glowing pad border that lights up and shows 1/4 PLAYERS READY when you step on it.
37. Build physical 3D glass-dome Cosmetic Pedestals — elevate them on waist-high lit columns with slowly spinning 3D rocket skins, live trail emitters, and floating price/name plaques underneath.
38. Add hub environmental storytelling props — parked fuel trucks, stacked tires, caution cones, floodlight towers, chain-link fences, and a hangar archway labeled ROCKET GARAGE.
39. Shrink and tighten the left-side Hub HUD menu (GARAGE, SHOP & CODES, CONTRACTS, RACES, SPECTATE at 0:08–0:31) — currently those 5 huge stacked bars eat ~25% of the screen; use compact square icon+label tiles along the left edge.
40. Add notification badges to CONTRACTS (when claimable) and SHOP (when Daily Reward is ready) just like the red 1 badge on GARAGE.
41. Move the SERVER DESTRUCTION co-op bar cleanly to the bottom of the top-center HUD or onto the 3D Hub Jumbotron so it doesn't collide with the 3D signs behind it (0:08–0:31).
42. Add a visible progress fill bar inside SERVER DESTRUCTION: 11,132 / 50,000 with a pulsing 2x FRENZY icon at the right end.
43. Polish the active 2x SERVER FRENZY ACTIVE! (5m left) state (3:34) — add celebratory gold sparkles/fireworks in the 3D hub and a sleek animated glow on the Rubble counter while Frenzy is live.
44. Add a clean One-Time Starter Pack pulsing badge on the Hub HUD after Run 3–4 (missing in the current build).
45. Make the Hub Jumbotron useful in 1-player servers — when No flyers airborne yet, cycle through TODAY'S TOP COURSE OF THE DAY RUNS, SERVER RECORDS, and TIP OF THE DAY instead of displaying an empty black screen.
46. Add a PLAY / LAUNCH! 3D rocket pad proximity prompt in addition to the bottom-right button so walking onto your own pad feels interactive.
47. Add a subtle floor path / painted guide lines connecting Spawn → Garage → Leaderboard → Race Pad → Launch Pads so new players instantly orient themselves.
48. Make DAILY COURSE and CONDEMN! buttons slightly more distinct — right now they are two identical yellow-gold pills sitting on top of LAUNCH! and 2x FRENZY; give CONDEMN! a prestige purple/crimson theme with a progress ring showing how close you are to unlocking it.
49. Add a compact Settings gear in the Hub top-right (matching the flight screen) for Music, SFX, Invert-Y, and Graphics Quality.
50. Add ambient hub audio — distant rocket launches, light wind, and upbeat garage/workshop background music.

## 3. Rocket Garage & Upgrade UX (51–75)

51. Zoom in and light the 3D Rocket ViewportFrame properly (0:02–1:28, 3:14–3:31) — currently the rocket is tiny and centered in a huge empty dark box; fill ~70% of the viewport height with a 3-point studio light rig and subtle pedestal floor.
52. Add drag-to-rotate + slow idle turntable spin on the Garage rocket ViewportFrame with a tiny "Drag to spin" icon hint.
53. Make the Garage preview match the actual in-flight rocket model — currently the Garage shows a plain vertical pill while flight shows a flat-winged orange brick. Use the exact same modular 3D rocket model in both places.
54. Visibly bolt on 3D track parts in the Garage preview as you upgrade — upgrading Engine should visibly enlarge the thruster bell & add side boosters; Hull should bolt on riveted nose armor; Warhead should add heavy payload fins/glowing core; Guidance should add sleek vectoring canards.
55. Play a juicy bolt-on particle burst + metallic wrench/power-up chime inside the ViewportFrame every time you buy an upgrade.
56. Add a visual scrollbar / scroll-fade gradient on the right-hand upgrade list so players immediately realize there are 4–5 upgrade cards per track (only 2 are visible at a time at 0:02–1:28).
57. Show live green +delta stat previews on the 4 left-panel stat pills (FUEL, HULL, SPEED, SPLASH) whenever you select/hover an upgrade card.
58. Wire SPEED and SPLASH (plus TURN and MAGNET) stat pills to real server-calculated rocket stats so all 4 pills update dynamically as you upgrade.
59. Add a visual progress bar inside the TIER MILESTONE banner (e.g., AFTERBURNER (2/4) with a glowing fill bar) and fix the /4 vs /12 math mismatch.
60. Show an unmistakable celebratory popup/flash when unlocking a Qualitative Tier Behavior (AFTERBURNER, THERMAL SURGE, ABLATIVE PLATING, REACTIVE SHELL, IGNITION, CORE LOCK) so players actually notice and understand the new power.
61. Add clear custom vector icons to every single upgrade line — replace the yellow egg on Fuel Efficiency and generic squares with crisp icons (fuel tank, flame efficiency, tachometer, shield, armor plate, magnet, air-brake flaps, ricochet arrow, explosion burst).
62. Highlight the currently selected Loadout button (1 • LOADOUT 1 vs 2 • LOADOUT 2) with a bright active border and checkmark, and allow renaming or tagging builds (SPEED, RAM, RICOCHET, ENDURANCE).
63. Show a visual comparison summary when switching Loadouts (or clarify whether Loadouts save equipped cosmetics + track preset/respec).
64. Make BUY 1x / BUY MAX toggle clearly show its active state — right now switching from orange BUY 1x (0:51) to purple BUY MAX (1:05) looks like a Robux button because purple is your Robux color! Keep it gold/cyan/white so players don't think BUY MAX costs Robux.
65. Show how many levels BUY MAX will purchase directly on the button (e.g., BUY +4 • 1,436 R instead of MAX 1,436 R) so players know what they're spending.
66. Dim unaffordable BUY buttons cleanly with a red price tag or lock tint instead of keeping them bright green.
67. Add a MAXED gold-tinted card border + star badge when an upgrade reaches 10/10 so maxing a line feels rewarding.
68. Move ROCKET GARAGE title down slightly or keep safe padding below the topbar inset on all aspect ratios.
69. Add a small TIER PROGRESS bar under the rocket name (Riveted Tin Rocket (Tier 1) → Alley Thruster Mk.II (Tier 2)) showing how many total track levels until the next Rocket Tier evolution.
70. Add quick-tap swipe support between ENGINE / HULL / WARHEAD / GUIDANCE tabs on mobile.
71. Show track-level completion badges on each tab (e.g., ENGINE 14/40 or a tiny green check when a track is fully maxed).
72. Add a subtle category tint to the upgrade card backgrounds matching the active tab (warm amber tint for Engine, cool cyan for Hull, crimson for Warhead, emerald for Guidance).
73. Prevent accidental LAUNCH FROM GARAGE! taps right next to the bottom-left Loadout buttons by adding a clear vertical gap.
74. Add a VIEW ALL TIER BEHAVIORS info tooltip (?) on the milestone banner so build-crafters can plan their Engine/Hull/Warhead/Guidance synergies.
75. Make BACK TO HUB smoothly pan the camera back onto your avatar in the 3D hub rather than hard-cutting.

## 4. Cosmetic Shop, Contracts & Condemn Modals (76–100)

76. Replace every generic gray shield icon in COSMETIC SHOP (3:37–3:45) with a live spinning 3D ViewportFrame showing the actual Hazard Stripe skin, Solid Gold rocket, Flame trail, or Shatter FX.
77. Add category tabs to the Cosmetic Shop (FEATURED | SKINS | TRAILS | SHATTER FX | AUDIO | PACKS) so players can browse everything cleanly.
78. Add Rarity Borders & Badges (RARE blue, EPIC purple, LEGENDARY gold) to every cosmetic card so a 249 R$ SOLID GOLD ROCKET SKIN looks noticeably more prestigious than a 49 R$ skin.
79. Build a working 3D PREVIEW modal — tapping PREVIEW opens a large interactive 3D showcase where you can spin the rocket skin, watch the trail stream live, or trigger a sample Shatter FX explosion with sound.
80. Add an EQUIPPED / OWNED / EQUIP state on shop cards so players can manage owned cosmetics right from the shop or Garage.
81. Move ENTER CODE and DAILY REWARD out of the Cosmetic Shop header (3:37) — give DAILY REWARD its own 7-day streak calendar popup with escalating Rubble + Day-7 exclusive skin, and give CODES a clean icon tab.
82. Add a SCALED RUBBLE PACKS tab showing dynamically scaled Rubble bundles (Small = 10x avg run, Medium = 30x, Mega = 100x) with clear "Best Value" callouts.
83. Add a GAME PASSES tab displaying 2x RUBBLE PASS (Launch Week 149 R$ / Reg 249 R$), VIP PASS (149 R$), and EXTRA LOADOUT SLOTS (119 R$) with crisp benefit bullet points.
84. Add an IMPACT / SHATTER FX preview strip showing real stylized comic starbursts (BOOM!, KABOOM!, SHATTER!, NEON GRID) to buy.
85. Add a THRUSTER AUDIO & LAUNCH HORN preview button (speaker icon) so players can hear the jet roar, plasma hum, or airhorn before buying.
86. Overhaul the DEMOLITION CONTRACTS modal (3:48) — add crisp icons for every contract (fuel tanker, core bullseye, propane barrel, glass pane, chain badge), bright progress fill bars, and glowing green CLAIM +420 R buttons.
87. Add a free 1x DAILY REROLL button next to each Contract so players aren't stuck on an objective they dislike.
88. Add a CONTRACT STREAK BONUS bar at the bottom of the Contracts modal (filling that empty bottom 40% void at 3:48) — e.g., Complete 3 Contracts → Bonus +500 R Crate!.
89. Actually include the DAILY COURSE panel or split it into its own clean modal (3:48) — show Today's Seed Name, Top 10 Leaderboard, Daily Score Threshold Reward, Your Daily Best, and a big FLY DAILY COURSE (MAXED LOANER) button.
90. Replace the plain yellow cylinder in CONDEMN! (3:57) with a dramatic 3D ViewportFrame of your Tier 4 rocket surrounded by a swirling glowing Condemn Aura (particles + golden/plasma halo).
91. Add clear CONDEMN NOW (+25% FOREVER) and NOT YET buttons at the bottom of the CONDEMN! modal (currently missing at 3:57).
92. Format CONDEMN! stats into a clean 2-column comparison card (BEFORE: 1.00x Rubble → AFTER: 1.25x Rubble + Lv1 Aura) with green checkmarks for KEPT FOREVER and red arrows for RESETS.
93. Show the exact lifetime damage requirement progress bar on the CONDEMN! modal when the player hasn't reached the unlock threshold yet.
94. Add a SPECTATE selector modal listing all currently flying players in the server with their live distance, active chain, and a 1-tap WATCH button (plus a clean STOP SPECTATING / NEXT FLYER overlay while watching).
95. Build the RACES (FFA / 2v2) lobby modal — let players create a Party (up to 6), invite hub players, pick FREE-FOR-ALL or 2v2 TEAMS, toggle EQUALIZED LOANER vs OPEN BUILDS, and hit START RACE.
96. Add a SOLO / BOT PRACTICE RACE option inside the Races modal so even a player in a 1-person server can test the shared-course first-hit race mechanic against 3 AI rival rockets.
97. Add a consistent dark-glass + bright-border card style across Garage, Shop, Contracts, Races, and Condemn so every modal feels part of one cohesive game.
98. Add subtle open/close TweenService spring animations on every modal (scale 0.92 → 1.0 over 0.18s).
99. Allow tapping outside any modal backdrop to close it (in addition to the red CLOSE button) for faster mobile navigation.
100. Ensure every modal fits safely inside 20:9 and 16:9 mobile viewports with zero clipped bottom cards or topbar collisions.

## 5. In-Flight HUD, Controls & Readability (101–125)

101. Move the Settings gear (⚙) out of the Score pill (1:31–3:05) — place it in a small separate circular button to the left of the Score pill or tucked beside the Roblox topbar so it never covers +22,863 R.
102. Add a crisp gas-can icon to FUEL, shield icon to HULL, and Rubble coin icon to SCORE — upgrade the tiny cramped icons currently inside the left ends of the bars.
103. Make the top HUD bars slightly slimmer and lower-profile so more sky and tall skyscraper tops stay visible on phone screens.
104. Add a red screen-edge pulse vignette + pulsing Fuel bar when Fuel ≤ 20% (2:48–3:05) so low fuel is felt peripherally.
105. Add a brief directional red damage flash on screen edges + Hull bar shake whenever you take impact damage.
106. Wire the clamped off-screen FUEL CELL directional chevron whenever Fuel ≤ 35%, pointing cleanly toward the next upcoming Fuel Cell or Tanker along the middle-left/middle-right screen edge.
107. Make the 5X CHAIN! badge visibly drain its yellow timer bar smoothly between hits, bounce-scale (1.18 → 1.0) on every impact, ignite with a subtle fire glow at 5X, and visibly crack/drop back to 1X if you fly empty air for 2.5–3s.
108. Add the live Rival Distance Tracker pin on the right edge of the screen during solo runs (▲ @PlayerX — 280m) so you feel the race against hub leaders.
109. Add a slim 1st / 2nd / 3rd Live Standings Pill at top-right during FFA/2v2 Races.
110. Make the left STEER STICK floating/dynamic — anywhere the left thumb touches the left half of the screen spawns the joystick center, fading to low opacity when idle.
111. Add clear active pressed states to THROTTLE and AIR-BRAKE — glowing animated border, slight scale-down, and bright flame/air-flap icon glow when held.
112. Move THROTTLE and AIR-BRAKE slightly lower-right with generous thumb separation and a subtle live speed arc around THROTTLE (removing the cramped 103 m/s • M1.4 sub-text clutter).
113. Add a non-blocking mid-run CONTRACT COMPLETE! slide-in toast (top-center, 2s) whenever a contract finishes mid-flight.
114. Add a non-blocking GATE SHATTERED! NEW PB! chime & slim top toast when flying through your own or a friend's distance gate.
115. Add a clean THEME TRANSITION subtle subtitle (e.g., ENTERING DOWNTOWN — BAND 3) fading in/out cleanly for 1.5s when crossing into a new stretch.
116. Add a visible +FUEL / +HULL floating delta badge right next to the Fuel/Hull bar when you grab a cell or smash a tanker (+25% floating up next to the bar, not colliding with +7% HULL over the Score pill as seen at 2:22!).
117. Fix the +7% HULL pickup text overlapping the top-right Score pill (2:22) — anchor pickup confirmation popups near the rocket or directly under the corresponding meter.
118. Hide the M0.8 / M1.5 Mach label unless you actually break Mach 1+ with AFTERBURNER, where a crisp SONIC BOOST! flash makes speed feel special.
119. Add a tiny GLIDE! indicator when fuel hits 0% (3:05) during the 0.75s engine-out coast so players know they can still steer into one last cell or core.
120. Polish the 1X EMERGENCY REFUEL? modal (3:08) — add a BlurEffect, brighten the SKIP (2s) button, show how close you are to your next Personal Best or Milestone (Only 120m from 7,500m!), and make the radial/bar countdown smooth.
121. Add a 1-second 3-2-1 or crisp IGNITION! launch beat when hitting LAUNCH! or FLY AGAIN so you don't spawn instantaneously mid-air at 0m • 56 m/s (1:31).
122. Add an optional HUD OPACITY or MINIMAL HUD toggle in Settings for content creators and skilled pilots.
123. Show an active 2x FRENZY mini-badge next to the Score pill during flight whenever Server Frenzy is active so players see their doubled earnings live.
124. Add a clean PAUSED / ABORT RUN option inside the flight Settings gear so players can return to the hub mid-run without waiting for fuel to drain.
125. Ensure touch-drag camera rotation is disabled during flight so accidental screen swipes never spin the chase camera away from the rocket.

## 6. Third-Person Camera, Rocket Model & Morphing (126–150)

126. Redesign the in-flight Rocket Models across all 5 Tiers — currently even Tier 4 (Apex Demolition ICBM, 1:31–3:05) looks like a stubby orange Lego brick with two flat paddles. Build sleek, unmistakable silhouettes: Tier 0: Taped cardboard tube + soda-bottle nozzle + crooked fins. Tier 1: Riveted tin fuselage + welded fins + brass nose cone. Tier 2: Twin-thruster street-rod rocket with intake vents. Tier 3: Heavy armored aero-breaker with angled ramming prow. Tier 4: Sleek multi-stage ICBM with glowing plasma core, swept delta wings, and quad thrusters.
127. Replace the flat solid-orange exhaust plank (1:48–3:05) with a layered volumetric thruster plume: bright white-hot inner cone, tapered translucent orange/cyan outer flame, and billowing smoke/ember particles that curve naturally behind turns.
128. Replace the solid orange dot on the road under the rocket (1:42, 1:57, 2:20, 2:45) with a soft, dark translucent drop-shadow (plus a subtle thin altitude ring only when within 15 studs of lethal ground contact).
129. Project a crisp, translucent 3D Aiming Reticle ~45 studs ahead of the rocket's nose — currently there is a tiny orange + sitting on the rocket (1:57, 2:45) that doesn't help aim at all.
130. Raise and pull the chase camera back slightly so the rocket sits cleanly in the lower-third of the viewport with an unobstructed sightline over the nose cone.
131. Add spring-damped lateral camera lag so the rocket visibly slides left/right in frame when banking hard, selling weight and momentum.
132. Increase visible rocket roll/bank angle (up to 30–35°) and pair it with subtle 5–7° camera banking into turns.
133. Add visible nose-pitch up/down animation when climbing/diving so altitude control feels like flying an aircraft, not an elevator.
134. Deploy animated air-brake flaps + blue reverse-thrust puffs on the rocket whenever AIR-BRAKE is held.
135. Add visible Afterburner rings / shock diamonds behind the nozzle when THROTTLE is held at high speed.
136. Widen camera FOV smoothly (70° → 84°) at full throttle and tighten (70° → 64°) on air-brake.
137. Make broken debris panels fade/disable camera occlusion within 14 studs of the lens so shattered chunks never slam into the camera.
138. Show live cosmetic wear on the rocket in flight — light smoke trail at <66% hull, sparks + dark smoke at <33% hull, and sputtering black exhaust puffs at <15% fuel.
139. Render equipped Rocket Skins cleanly over the morphed rocket mesh (Hazard Stripe, Solid Gold, Chrome, Lava) without hiding the upgraded thrusters/armor/fins.
140. Render equipped Rocket Trails as sleek dual wingtip ribbons + center thruster stream instead of one thick center ribbon.
141. Add a subtle glowing CONDEMN AURA trailing around the fuselage for prestiged players.
142. Add a brief dramatic 0.6s crash/spin-out camera beat on Hull-zero or Ground-crash before the Run Complete card pops in.
143. Add a smooth 1.2s launch pad camera sweep at run start (rocket ignites on pad, blasts off into the canyon, camera settles smoothly behind it).
144. Add subtle wind-streak speed lines around the screen perimeter when flying above 100 m/s.
145. Add gentle auto-leveling when the player releases the steer stick so the rocket stabilizes cleanly horizontally.
146. Add a visual soft-deflection spark + camera nudge when grazing the invisible canyon side/ceiling boundaries.
147. Add a slight nose-wobble / sputter shake during the 0% fuel glide phase.
148. Make the rocket visibly glow/pulse briefly when qualitative tier behaviors trigger (ABLATIVE PLATING absorbing a stone hit, SHOCKWAVE firing, IGNITION lighting wood on fire, CORE LOCK nudging aim).
149. Show non-colliding rival rockets cleanly in FFA/2v2 with crisp team-colored wingtip ribbons and sleek overhead distance tags (#1 • @Alex).
150. Add a subtle ground-skim dust wake when flying within 10 studs of the canyon road at high speed.

## 7. Destruction Physics, Cracks, Popups & VFX Juice (151–175)

151. Replace the MS-Paint black X crack texture (2:00, 2:51) with real stylized fracture decals — spiderweb shattering for Glass, splintered jagged cracks for Wood, and deep masonry fissures for Stone/Steel at 66% and 33% health.
152. Fix the overlapping CRUNCH! plain-text spam (1:45, 1:57, 2:22, 2:28, 2:37, 2:40) — replace plain yellow text with stylized comic-book starburst graphics (1 active at a time, capped to heavy/core hits, scaled cleanly with a 0.4s pop-and-fade).
153. Cap and stagger world-space Rubble popups (+51 R (5x), +117 R (5x), +385 R (5x) at 2:51) — pool/merge rapid simultaneous panel hits into one punchy cumulative popup per structure so numbers don't pile into an unreadable clump.
154. Scale popup size and color by hit importance — small white for glass, medium orange for wood/stone, large gold-outlined burst for Cores and Explosive Chain Reactions.
155. Make structural collapses genuinely cascade — knocking out a lower load-bearing pillar should visibly tilt and topple the upper floors onto neighboring buildings.
156. Differentiate debris VFX per material — sparkling cyan translucent shards for Glass, spinning plank splinters for Wood, gray rubble chunks + billowing dust clouds for Stone, and glowing orange sparks + bent plates for Steel.
157. Add a punchy radial fireball + expanding shockwave ring when detonating Propane Depots or Landmark Cores.
158. Add 20–30ms client-side micro-hitstop on heavy Stone, Explosive, and Landmark Core breaks so big hits feel weighty and crunchy.
159. Add directional impulse-scaled camera shake — light rattle on Glass, solid thump on Wood, heavy punch on Stone/Core/Explosions.
160. Show visible burning flames + rising smoke on wood structures hit with Warhead's IGNITION tier behavior.
161. Show a visible expanding cyan/gold ring on the first impact of each run when SHOCKWAVE triggers.
162. Show a clear metallic spark shower + heading-snap trail on RICOCHET deflections so players actually feel and see banked ricochet shots.
163. Add pitch-escalating musical shatter SFX tied to 1X → 5X CHAIN! (each hit steps up a pentatonic note).
164. Add distinct, punchy material impact audio — high crystalline glass shatter, crunchy wood snap, deep sub-bass concrete crumble, resonant steel clang.
165. Add dynamic thruster + rushing wind audio loops whose pitch and volume track throttle speed and drop sharply on air-brake.
166. Add an unmistakable engine cough/sputter SFX at ≤15% fuel so players hear the danger without staring at the top-left corner.
167. Add mobile haptic feedback (HapticService) — crisp light tap on glass, heavy thud on stone/core, rhythmic double-pulse on 15% fuel sputter.
168. Shrink debris smoothly to 0 scale over the final 0.4s of its 2s lifetime instead of abruptly vanishing in mid-air.
169. Add a visible pickup absorption arc — when you grab a Fuel Cell or smash a Fuel Tanker, shoot 3–4 glowing energy orbs curving into the back of your rocket.
170. Add a crisp holographic shatter VFX + celebratory chord when bursting through a Distance Gate.
171. Tone down white-out spark bloom right in front of the nose (2:51) so impacts look explosive without blinding your next 100 meters of sightline.
172. Add scorch/crater decals on the road where explosions or collapsed cores slam down (recycled in a lightweight pool).
173. Make CORE LOCK (Guidance max tier) visually draw a subtle brief lock-on bracket around the nearby core when air-braking so the player feels the guidance assist working.
174. Add a celebratory slow-mo / starburst confetti burst when crossing a major distance milestone (1,000m, 2,500m, 5,000m).
175. Add a LOW DEBRIS mode (linked to Settings Quality) that halves particle counts and caps awake debris at 75 parts for older phones.

## 8. Open-Air Landscape, Lighting & Building Architecture (176–200)

176. Delete the solid flat brown canyon walls still appearing in Suburbia (1:34–1:37) — open the sides completely to rolling green hills and a dense stylized pine/oak forest tree line.
177. Replace the blinding solid-white neon window rectangles in Downtown (1:48–2:31, 2:54–3:05) — those huge glowing white slabs look harsh and flat; use dark architectural skyscrapers with subtle painted/textured window grids and selective warm/cyan accent lights.
178. Replace the flat blue-gray concrete side walls + yellow T-poles in Construction (2:08–2:14, 2:34) with open distant hillsides, silhouetted tower cranes, steel girders, and highway overpasses outside the corridor.
179. Implement the localized reactive boundary shimmer — keep the flight walls 100% invisible until the rocket drifts within 15 studs of the side/ceiling, then fade in a sleek localized hex-grid / wind-shear shimmer right at the boundary.
180. Batch exterior forest trees into low-poly multi-tree MeshPart clusters (Anchored=true, CanCollide=false, CanTouch=false, CanQuery=false, CastShadow=false) pooled per segment so lush scenery costs near-zero FPS.
181. Add a stylized daylight skybox with crisp clouds, warm sun, and distant mountain/city horizon silhouettes instead of flat cyan + blurry streaks.
182. Tune Lighting Atmosphere density, haze, and glare so the far end of the canyon fades smoothly into atmospheric perspective instead of ending in a hard rectangular cut-off (1:34, 1:42, 2:08).
183. Add smooth segment fade/scale-in at the horizon so new stretches never pop abruptly into view.
184. Shift ambient sun angle and sky tint subtly per theme stretch (crisp morning Suburbia → bright midday Main Street → dusty amber Construction → golden-hour Downtown → dramatic sunset Deep Bands).
185. Replace repetitive 2-pillar "bus-stop / table" structures (1:31, 1:37, 2:00, 2:08, 2:34, 3:00) with varied architectural silhouettes: pitched-roof suburban homes, stepped art-deco towers, multi-bay warehouses, billboard gantries, and suspended skybridges.
186. Eliminate floating/disconnected blue slabs (1:42, 2:08, 2:34) — every elevated floor or bridge must connect cleanly to support columns or canyon piers.
187. Upgrade Glass, Wood, Stone, and Steel material visuals — crisp framed window mullions on Glass, warm plank grain + trim on Wood, beveled brick/concrete blocks on Stone, and dark riveted steel with yellow/black hazard stripes on Steel.
188. Add non-colliding roadside dressing along the corridor floor edges: sidewalks, curbs, streetlamps, trees, hydrants, traffic cones, crosswalks, and boxy parked cars to amplify the sense of scale and speed.
189. Upgrade the asphalt road surface — add subtle worn asphalt texture, crisp lane stripes, distance painted on the tarmac every 500m (500m, 1000m, 1500m), and shoulder rumble strips.
190. Design recognizable 3D Landmark Set-Pieces every ~400m — a giant steel truss suspension bridge, a twin-tower skybridge arch, a red-and-white refinery depot, a downtown clocktower, and a rooftop billboard complex.
191. Model actual 3D Landmark Cores — replace the plain giant gray sphere (1:42) and boxy roof blocks with recognizable miniature water towers on stilts, steel bank vaults, satellite radar dishes, and glowing power reactors.
192. Add intentional "breather" clearings between dense clusters so players can read upcoming pickups and plan their chain line.
193. Design intentional verticality — place high aerial skybridges and low street tunnels in the same stretch so players actively steer up and down instead of cruising at one altitude.
194. Design risk-priced target pockets — tuck high-value Cores or Fuel Cells inside glass-fronted storefronts or behind destructible brick walls so players weigh hull cost vs. reward.
195. Add subtle architectural variety within each theme (3–4 muted color palettes per stretch for roofs, awnings, and trim) so consecutive buildings don't look copy-pasted.
196. Use material contrast intentionally — keep exterior scenery slightly softer/desaturated so bright destructible structures, red explosives, and glowing pickups pop immediately at 100+ m/s.
197. Ensure no building roofs or columns clip into each other during procedural placement (visible overlap at 1:48, 2:17).
198. Keep the first 150m teaching stretch unmistakably inviting — wide open Suburbia avenue, bright glass archways directly on center line, and zero confusing clutter.
199. Add distant animated background details (slowly rotating crane booms, blinking red skyscraper beacon lights) for zero-physics life.
200. Ensure CastShadow is enabled selectively on major foreground structures (on High quality) so the canyon has crisp sunlight-and-shadow depth.

## 9. Pickups, Updrafts, Cores & Environmental Toys (201–225)

201. Shrink and declutter the giant red Bullseye Core icons — currently 3–4 huge flat red-and-white targets stack on top of each other dead-center (1:45, 2:08, 2:17, 2:22, 2:34, 2:42); shrink them by ~50%, fade them in only within 160 studs, and hide them once within 25 studs so you see the actual 3D core.
202. Replace flat 2D Fuel squares (1:40, 1:42, 1:51, 2:02, 2:05, 2:20) with a chunky, bobbing, spinning 3D Neon-Lime/Orange Fuel Jerrycan model.
203. Add a tall, thin vertical light-pillar beacon shooting up from every Fuel Cell (visible from 250+ studs over rooftops) so players can spot fuel lines early and plan their throttle.
204. Replace flat 2D blue Shield icons (1:48, 2:14, 2:20, 2:31, 2:57, 3:05) with a spinning 3D Electric-Cyan Hexagonal Shield model + thin cyan vertical light beacon.
205. Replace flat black-and-yellow Star circles (1:31, 1:34, 1:37, 2:00, 2:11, 2:25) with a spinning 3D Golden Star / Rubble Crate + subtle gold sparkle beacon.
206. Model Destructible Fuel Tankers as unmistakable 3D cylindrical red-and-white hazard tanker trucks/barrels with a bold painted fuel icon and pulsing base ring.
207. Model Destructible Shield Depots as unmistakable 3D blue capacitor crates with a glowing energy core and shield decal.
208. Overhaul Updrafts / Boost Columns (barely visible faint streaks at 1:34, 1:40, 2:14) into bold rising cyan-white swirling wind helices (Beam ribbons) with animated upward-scrolling chevron arrows (▲ ▲ ▲) inside the column.
209. Give Updrafts unmistakable tactile feedback — strong upward lift boost, wind-whoosh SFX, brief speed surge (THERMAL SURGE tier behavior), and a crisp UPDRAFT LIFT! subtle flash.
210. Model Propane / Explosive Depots as unmistakable bright red hazard barrel clusters with yellow flame/explosion decals and a faint red danger ring around their blast radius.
211. Add subtle glowing base rings under all floating pickups so their exact 3D depth in the corridor is easy to judge in third-person perspective.
212. Ensure pickups never spawn half-embedded in roofs or pillars (tighten clearance checks in segment generation).
213. Add a clean color-coded screen-edge micro-flash on pickup collection (lime/orange for Fuel, cyan for Shield, gold for Score).
214. Make the Pickup Magnet visually pull nearby cells toward the rocket (smooth lerp curve over 0.2s) so upgrading Pickup Magnet Radius feels super satisfying.
215. Add a subtle off-screen / distance-scaled icon fade on pickups so faraway icons stay crisp and small rather than cluttering the horizon.
216. Highlight structural load-bearing weak points with clean painted yellow-and-black hazard beams or glowing structural joints instead of billboard text.
217. Make Distance Gates sleek, thin translucent holographic archways positioned cleanly along the canyon edges with a crisp overhead banner (YOUR BEST • 7,490m or KING @Alex • 8,100m).
218. Color-code Distance Gates clearly — Gold for Personal Best, Cyan for Friends/Hub Leaders, Purple/Gold for Course of the Day #10 and #1.
219. Render the Course of the Day #1 Ghost as a sleek translucent golden rocket + dotted ribbon trail flying live ahead of you on Daily Course runs.
220. Add a 1-second glowing trail highlight on the per-player refill orb left behind when another racer destroys a Fuel Tanker in FFA/2v2 Races.
221. Add a distinct audio chime for each pickup type (glug/power-up for Fuel, crystalline shield hum for Hull, bright coin ding for Score).
222. Ensure Steel deep-course structures look unmistakably heavy and menacing (dark riveted girders + caution stripes) so players know to avoid ramming them without a Ram build.
223. Add occasional high-altitude "Sky Bonus Rings" (aerial score rings above tall towers) to reward players who ride Updrafts high into the canyon.
224. Add a clear visual cooldown/ready indicator on ABLATIVE PLATING (e.g., a subtle cyan shield shimmer on the rocket's nose until it absorbs your first stone hit).
225. Ensure pickup collection hitbox is slightly generous (+20% sphere margin over visual size) so close fly-bys at 110 m/s feel fair and responsive.

## 10. Economy, Hull/Chain Balance, Races & Retention Polish (226–250)

226. Re-balance Hull damage & regen immediately — nerf Nano-Hull Patch regen, cap Reactive Shell refund, and scale Stone/Steel impact damage up in deep distance bands (2,000m+) so players actually risk dying to Hull Zero instead of finishing 7,490m at 100% HULL.
227. Re-balance Fuel economy & run length — a 7,490m run taking ~97s and paying +22,863 R lets a player max almost everything in 2–3 runs; tighten deep-band fuel scarcity and smooth the Rubble payout curve so progression across all 4 tracks + Condemn spans multiple sessions.
228. Fix the 5X CHAIN! decay window — enforce a crisp 2.5–3.0s timer that visibly drains and resets to 1X if you miss structures, making chain maintenance a real skill test.
229. Tighten 2x THIS RUN (25 R$) trigger — show it only on genuinely standout runs (new Personal Best or >1.5x recent average), not every run, so it feels like a high-value impulse moment.
230. Scale Demolition Contract payouts dynamically with your current track/Condemn tier (right now +95 R / +226 R at 3:48 is tiny compared to +22,863 R run payouts).
231. Verify four-build divergence in live feel — ensure a maxed Endurance, Ram, Ricochet, and Speed build genuinely fly and score differently rather than one maxed everything-rocket.
232. Make AIR-BRAKE meaningfully useful — give it sharper deceleration + CORE LOCK precision bonus so skilled players actually use it to line up tricky high-value cores.
233. Implement full Shared-Course FFA & 2v2 Races — one authoritative server course, first-hit claims building/core damage, per-player instanced Fuel/Shield pickups (and 8s refill orbs on destroyed tankers), non-colliding rockets, and Emergency Refuel strictly disabled.
234. Add a crisp Post-Race Podium / Results screen showing 1st/2nd/3rd (or Winning Team), damage claimed, cores stolen, placement bonus Rubble, and a 1-tap REMATCH button.
235. Add a PLAY WITH FRIENDS (+10% RUBBLE) social bonus when friends are in the same server to encourage friend-joins.
236. Add a 7-Day DAILY LOGIN REWARD streak culminating in a free exclusive Rocket Skin or Shatter FX on Day 7.
237. Add MILESTONE ACHIEVEMENTS / BADGES (e.g., First 1,000m, 5,000m Club, 100 Cores Smashed, First Condemn, Win 5 Races) that grant Roblox Badges + free unlockable cosmetics.
238. Add a NEW PLAYER STARTER PACK trigger after Run 3–4 (59 R$: Hazard Stripe skin + Flame trail + 30m 2x Rubble + starter Rubble boost) with a clean 3D preview popup.
239. Wire all §8 Monetization Product/Pass IDs in Creator Hub so every Robux button (2x This Run, 2x Frenzy, Emergency Refuel, Extra Loadouts, Cosmetics, 2x Rubble Pass, VIP) triggers a real MarketplaceService prompt instead of a Stage 5 error banner.
240. Add a LAUNCH WEEK SALE visual anchor on 2x Rubble Pass (~~249 R$~~ 149 R$) in the Shop.
241. Add a GIFT PASS / FRENZY shoutout in chat and hub fireworks whenever someone triggers Server-Wide 2x Rubble Frenzy.
242. Add a concise 3-step visual onboarding highlight for brand-new players (Run 1: fly through glass → Run 1 end: pulsing arrow to Garage → buy first upgrade) without text walls.
243. Polish the RUN COMPLETE stat breakdown — show Max Chain, Cores Smashed, Contracts Progress, and a clean NEXT MILESTONE bar (e.g., 7,490m / 10,000m → Unlock Neon Trail).
244. Add a subtle PERSONAL BEST DELTA on Run Complete (+5,500m vs. previous PB!) to amplify the dopamine of a breakthrough run.
245. Add a SHARE / SPECTATE hub callout only for genuinely big server moments (new Server Record, Condemn Prestige, 2x Frenzy, Race Win) — never for routine single core hits.
246. Verify v5 → v2.2 DataStore wipe/segregation before Public flip so no SelfTest or inflated dev-test Rubble (85,643 R) leaks into live leaderboards.
247. Add automated CI SelfTest coverage for the newly spotted regressions — specifically asserting: (a) Contracts increment on tanker/core/propane kills, (b) Hull actually takes net damage on heavy stone impacts even with Nano-Hull Patch, (c) 5X CHAIN! resets to 1X after >3s of no impacts, and (d) BUY MAX never hits rate_limited.
248. Add automated CI layout checks ensuring zero BillboardGui AlwaysOnTop hub overlap, zero Roblox topbar collision (GetGuiInset), and hidden mobile Jump button during Garage/Shop/Hub-bottom-right/Flight.
249. Run a low-end Android device FPS pass verifying 60 FPS lock through Downtown with pooled exterior scenery (CanCollide/CastShadow = false) and active debris collapses.
250. Lock in Discovery Thumbnails & Icon using real high-res renders of the upgraded Tier 4 rocket banking past a collapsing Downtown core with a glowing Fuel Cell beacon ahead and an open-air skyline/forest behind.

---

## Michael's Top 8 "Fix Today" Priorities (verbatim — his sequencing guidance)

"If you want the next build to jump straight from "promising prototype" to "ready to show players," knock these 8 out first:
1. Fix the broken systems: Wire Contract tracking (#1), nerf Nano-Hull Patch / Reactive Shell so Hull can actually drop (#2), fix the 5X CHAIN! timer drain (#14), and fix BUY MAX rate-limiting (#7, #25).
2. Fix the 4 mobile UI bugs: Hide the default Roblox Jump button (#3), move ⚙ off the Score pill (#4), fix CRUNCH! / Distance Gate clipping (#9, #10), and add the missing Confirm/Cancel buttons to CONDEMN! (#11).
3. Clean up the 3D Hub: Switch to daylight, replace overlapping AlwaysOnTop text with physical SurfaceGui signs, put real rockets on pads, fix the neon-yellow crown slab, and replace PodiumAvatar (#16, #17, #26–#31).
4. Upgrade the Rocket & Camera: Build sleek Tier 0–4 models matching the Garage ViewportFrame, replace the flat orange exhaust plank + orange ground dot, and project the aiming reticle 45 studs ahead (#51–#54, #126–#129).
5. Fix the Cosmetics Shop: Replace the gray shield placeholders with live spinning 3D ViewportFrame previews and rarity borders (#76–#79).
6. Kill the MS-Paint X cracks & giant red bullseyes: Swap in real fracture decals and smaller, distance-faded core markers (#151, #201).
7. Open up the Landscape: Delete the brown Suburbia tunnel walls and harsh white neon Downtown slabs in favor of pooled low-poly forests, hills, and textured skylines (#176–#182).
8. Make Pickups & Updrafts pop: 3D Jerrycans, Hex-Shields, vertical light beacons, and swirling wind-chevron Updrafts (#202–#208)."
