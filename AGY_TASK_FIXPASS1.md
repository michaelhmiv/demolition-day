# AGY TASK — Demolition Day Fix Pass 1 (Michael's 100-item playtest list)

You are the builder (Neon Medium, Antigravity). Michael played the published v2.1 build (place v6/v7) and handed over the 100-item fix/improvement list below, VERBATIM. His instruction: **address all of it, ensure EVERY single comment is addressed, and put a new build on Roblox when done.**

## Coverage discipline (approved-spec rule — non-negotiable)

- Maintain `COVERAGE_FIXPASS1.md` in this repo: exactly 100 rows, numbered and quoted as below. Every row closes with ONE of:
  (a) **implemented + verified** — with the fresh evidence named (SelfTest check / Lune spec / look-check render / structure assertion),
  (b) **implemented with deviation** — state the deviation plainly; it goes to Michael for a ruling,
  (c) **blocked** — with the evidence for why.
- NO item may be silently dropped, merged away, or marked done on assertion alone. The supervisor (Jeff) verifies rows against the actual build.
- Michael's top-5 impact order, if sequencing matters: (1) third-person rocket + trail, (11–12) zero-damage clipping fix + panel fracture, (21–22, 33–34) the mobile UI overlaps, (53–57) varied multi-story structures, (65–68) readable gates/updrafts/3D pickups.
- House gates still apply: CI green on the exact commit (StyLua → Selene → luau-lsp strict → Lune → Rojo build → structure assertions), the §9B SelfTest clean against the published version, physics budget (150 awake parts) respected, server authority untouched, CFrame-only authoring (never `Position` in Rojo `$properties`).
- Publish path: supervisor builds with Rojo 7.7.1 and publishes via the connector helper (`roblox-api publish 10781248815 93527447120514 <file>`) — Published versions on the Private universe per Michael's single-universe ruling; then the version-pinned SelfTest. Leave the tree committed-ready at slice boundaries and keep GAME.md + COVERAGE_FIXPASS1.md current; the supervisor handles git/PRs/CI/publish.
- Several items reference Michael's screen recording timestamps (0:04, 0:07, etc.) — treat them as defect reports of the shipped build, not as files you need.

---

## 1. Third-Person Camera & Rocket Presence (1–10)

1. Switch to an over-the-shoulder / chase third-person camera positioned slightly behind and above the rocket so the player can judge their exact wingtip/nose clearance against structures.
2. Add spring-damped camera lag so the rocket leads slightly into turns (shifting left/right in frame when steering) rather than staying rigidly bolted to screen center.
3. Add subtle camera roll (banking) of 5–10° into turns so steering feels like flying an aircraft instead of sliding a box.
4. Render the actual starter Bottle/Cardboard Rocket model in flight with visible fins, nose cone, and taped-on booster silhouette.
5. Attach a live thruster flame & smoke trail to the rocket's tail that lengthens and brightens when THROTTLE is held and shrinks during AIR-BRAKE.
6. Project a subtle 3D aiming reticle / flight-path dot ahead of the rocket's nose so players know exactly where they are going to strike in third-person perspective.
7. Add a soft ground-shadow / altitude ring directly beneath the rocket on the canyon floor so players can judge how close they are to a lethal ground crash.
8. Show visible hull damage on the rocket itself (sparks at <66% hull, dark smoke at <33% hull, glowing red nose after stone hits).
9. Pull the camera slightly back and widen FOV (e.g., 70° → 85°) as throttle speed climbs to sell acceleration.
10. Add a brief 1.5-second launch camera sweep at run start (rocket igniting on the launcher before the camera settles behind it) instead of teleporting straight into the canyon.

## 2. Collision, Hitboxes & Destruction Physics (11–20)

11. Fix the zero-damage clipping bug immediately — in the recording (0:04, 0:12, 0:17), you fly straight through structures and rooftops while staying at 100% hull and 0 dmg. Verify the swept spherecast radius matches the visible rocket + camera offset.
12. Unanchor and fracture struck panels on impact so hitting a glass storefront or wood roof actually blasts planks and shards outward instead of ghosting through static geometry.
13. Add visible 66% and 33% crack textures/decals onto damaged wood, stone, and steel panels so partially damaged structures read mid-flight.
14. Trigger structural collapse when load-bearing pillars break — right now the 2-pillar structures sit rigidly; knocking out one leg should topple the roof slab onto adjacent targets.
15. Implement visible ricochet deflection when grazing stone/steel at a shallow angle, visibly kicking the rocket's heading into a new line with a spark shower.
16. Add a forgiving pickup magnet sphere — at 0:07 and 0:19 you pass right next to glowing red/cyan pickups without collecting any (+0 Rubble pickups banked).
17. Distinguish rooftop scrapes from lethal ground crashes so skimming the top of a building deals normal impact damage instead of silently clipping or ending the run.
18. Add an explosive chain-reaction radius to red fuel/propane props so hitting them detonates nearby structures in a visible shockwave.
19. Spawn debris with outward impulse + angular velocity + 2-second shrink-out lifetime so collapses look dramatic while staying under the 150 awake-part budget.
20. Add a 0.25s post-impact invulnerability window per panel so a single structure doesn't double-charge hull integrity on consecutive frames.

## 3. Mobile HUD & UI Bug Fixes (21–32)

21. Fix the Roblox Topbar overlap on the Fuel bar — the Roblox menu, chat, and voice icons completely cover the left half of the orange Fuel meter. Respect GuiService:GetGuiInset() or shift the top HUD row down ~56px on mobile.
22. Disable the default Roblox mobile Jump button during flight — the blue jump circle is sitting directly on top of the AIR-BRAKE button in the bottom-right corner.
23. Make the Fuel, Hull, and Score HUD capsules slimmer and semi-transparent — right now the thick dark boxes eat too much of the upper viewport on a wide phone screen.
24. Add icons to the top meters (a gas can/flame icon for Fuel, a shield/wrench icon for Hull, a rubble/star icon for Score) so kids read them at a glance without reading tiny labels.
25. Fix the RUN SCORE display confusion — it currently shows 0 (+18 R) with an unlabeled empty gray bar next to it. Clearly separate Run Score / Rubble from the Destruction Chain timer bar, and hide the chain bar when no chain is active.
26. Add a floating live distance counter (e.g., 1,532m) subtly tucked under the Score box so players feel progression every second.
27. Pulse and flash the Fuel bar red at ≤20% fuel (alongside the ! indicator) with a subtle red screen-edge vignette when critically low.
28. Flash the Hull bar and briefly tint the screen edges whenever you take impact damage so you feel the cost immediately.
29. Remove the tiny STEER STICK text label once the player touches the stick, and make the joystick floating/dynamic on the left half of the screen so thumbs don't miss the target circle.
30. Add icons and active press states to THROTTLE and AIR-BRAKE (scale down slightly, brighten border, show flame/brake icon) so you can tell when they are engaged.
31. Move THROTTLE and AIR-BRAKE slightly closer to the bottom-right thumb arc with clear spacing between them to prevent accidental fat-fingering.
32. Add a subtle live speed / Mach indicator (or small arc around the throttle button) so the speed difference between cruise, throttle, and air-brake is readable.

## 4. Run-End Screen & Flow Fixes (33–42)

33. Fix the SERVER RECORD! banner overlap — at 0:23, the orange banner collides with both the Roblox topbar and the RUN COMPLETE — FUEL EMPTY title. Anchor server callouts cleanly below the topbar inset or queue them after the modal header.
34. Fix the button overlap at the bottom of the Run Complete card — FLY AGAIN and HUB / UPGRADES currently cover TOTAL RUBBLE EARNED +18 RUBBLE. Use a UIListLayout or UIPadding with AutomaticSize / UISizeConstraint so elements never overlap on 20:9 phones.
35. Add a 0.5-second dramatic crash/engine-out beat before popping the Run Complete modal so the screen doesn't snap abruptly from flight to a flat box.
36. Animate the Rubble payout counting up (rolling odometer effect with ticking audio) rather than dumping static text instantly.
37. Highlight the biggest stat of the run (e.g., green badge for NEW PERSONAL BEST!, gold badge for MAX CHAIN 4x!, or BEST STRUCTURE HIT).
38. Show active Demolition Contract progress bars directly on the run-end card (e.g., Shatter 40 Glass: 14/40) so players have an immediate reason to hit FLY AGAIN.
39. Surface the 2x THIS RUN (25 R$) impulse button right next to the Rubble total whenever the player hits a standout run or new PB.
40. Add a 1x EMERGENCY REFUEL (25 R$) prompt with a 3-second radial countdown before finalizing a normal run end (disabled on Course of the Day).
41. Show exact next-upgrade affordability on the HUB / UPGRADES button (e.g., UPGRADE READY! with the pulsing red dot instead of a generic 1).
42. Add a subtle blurred/darkened backdrop behind the Run Complete card while keeping the smoking wreck of your rocket visible in the canyon behind it.

## 5. Controls & Flight Feel (43–52)

43. Add a brief nose-pitch visual response when steering up/down so altitude changes feel responsive rather than like an elevator.
44. Give THROTTLE a noticeable speed burst — in the recording, forward speed feels constant and somewhat floaty from 0:00 to 0:22.
45. Make AIR-BRAKE deploy visible air-brake flaps on the rocket and noticeably decelerate you so you can line up tight core shots.
46. Add gentle auto-leveling when the steer stick is released so the rocket naturally stabilizes horizontally instead of drifting into the floor or walls.
47. Add soft-bounce deflection on the canyon walls and ceiling with a spark/scrape effect so you never feel stuck grinding along a wall.
48. Make thermal updrafts actually impart strong, readable vertical lift when you fly through them (with a quick upward whoosh and temporary altitude boost).
49. Tune steering sensitivity with an exponential curve (fine precision near stick center, fast hard banking at full deflection).
50. Add a small grace hover / glide-down curve when fuel hits 0% (1 second of sputtering glide before run end) so you might barely scrape into one last fuel cell or structure.
51. Add optional invert-Y toggle in a tiny gear icon in the hub for players who prefer flight-stick vertical steering.
52. Add haptic vibration feedback on mobile (HapticService) — light tap on glass shatter, heavy thud on stone/core, subtle rumble while holding throttle.

## 6. Structures, Scale & Procedural Variety (53–64)

53. Replace the repetitive 1-story "table/bus-stop" templates — almost every structure in the recording is two stubby pillars with a flat roof. Build tall, readable silhouettes (2–5 story towers, billboards, water towers, bridge arches, scaffolding).
54. Vary structure heights dramatically so players actually have a reason to steer vertically (high aerial towers, mid-air catwalks, low street storefronts).
55. Add recognizable architectural details — window frames, roof ledges, awnings, cross-bracing, balconies, AC units, and signage so structures read as buildings, not gray blocks.
56. Visually differentiate themed stretches — Suburbia (pitched-roof houses, white fences, trees), Main Street (colorful storefronts, awnings, streetlamps), Construction (yellow steel girders, cranes, concrete slabs), Downtown (tall glass skyscrapers, rooftop spires).
57. Make Glass, Wood, Stone, and Steel unmistakably distinct at 100mph — glossy bright cyan-tinted glass with mullion frames, warm planked wood with grain, chunky beveled gray brick/stone, dark riveted industrial steel with hazard stripes.
58. Place obvious landmark set-pieces every ~300–400m (a giant water tower, a suspension arch, a clocktower, a fuel depot complex) to break up the rhythm.
59. Add intentional "breather" clearings between dense clusters so players can read the upcoming stretch and plan their line.
60. Design risk-priced pockets — e.g., put a glowing fuel cell inside a glass storefront or right behind a destructible brick wall so you have to smash through to grab it.
61. Add elevated bridges and overhead arches spanning the canyon so players can choose to fly under, over, or through them.
62. Highlight structural weak points / load-bearing columns with subtle visual cues (cracked masonry, yellow support beams, glowing core housings) so precision flying is readable.
63. Scale up Landmark Cores into recognizable objects (red-and-white water tanks, golden bank vaults, glowing reactor orbs) instead of plain yellow neon blocks sitting on roofs.
64. Ensure the first 150m teaching stretch has a wide, inviting glass archway right on the center line so a brand-new player immediately shatters something in the first 3 seconds.

## 7. Pickups, Updrafts & Distance Gates Readability (65–74)

65. Fix the giant opaque neon-yellow horizontal bar (0:00–0:01, 0:12–0:13) — right now it looks like a rendering glitch blocking the entire screen. Turn distance gates into sleek, translucent holographic archways/ribbons with crisp floating text (PB — 1,531m or PLAYERX — 1,200m).
66. Animate distance gates shattering into holographic pixels with a celebratory chime when you fly through them.
67. Replace the plain translucent white cylinders (updrafts) with rising translucent wind ribbons, spinning air rings, and upward-drifting dust/leaf particles so players instantly recognize them as lift columns.
68. Replace raw glowing cubes/spheres with recognizable 3D pickup models — a jerrycan/battery cell for Fuel (bright orange/green), a hexagonal energy shield for Hull/Shield (electric blue), and a spinning star/gem/rubble crate for Score Bonus (gold).
69. Add gentle bobbing, spinning, and a ground beacon/halo to all pickups so they pop against structures from 150 studs away.
70. Model destructible Fuel Tankers and Shield Depots as distinct props (e.g., cylindrical red-and-white hazard tanker trucks/barrels with a fuel icon, blue capacitor crates with a shield icon) instead of plain neon cubes.
71. Add subtle off-screen / edge-of-screen chevron indicators when a rare Fuel Cell is just ahead on an alternate lane while your fuel is below 30%.
72. Add a clean color-coded pickup collection flash (green/orange pulse on fuel grab, blue pulse on shield grab, gold burst on score pickup) with a +25% FUEL / +30% HULL world-space popup.
73. Prevent pickups from spawning clipped inside solid roofs — several yellow cubes in the video sit flush/half-embedded on top of flat roofs.
74. Differentiate explosive hazards (propane tanks) from Fuel Tankers clearly (e.g., bright red hazard barrels with a flame/explosion decal vs. glowing green/orange fuel cells).

## 8. Environment, Lighting & Visual Polish (75–84)

75. Break up the flat brown "cardboard box" canyon walls — add layered rock/cliff terraces, canyon strata, billboards, industrial pipes, or city skyline silhouettes along the canyon rim.
76. Add a road/street texture to the canyon floor (asphalt, lane markings, dirt/gravel shoulders, sidewalks) — ground markings also dramatically increase the sense of speed as they rush underneath you.
77. Add Roblox Atmosphere and distance fog so the far end of the canyon blends naturally into the horizon instead of abruptly terminating in a flat cyan rectangle.
78. Add a stylized skybox with clouds and distant city/mountain silhouettes above the canyon walls so the world feels huge and alive.
79. Add decorative non-colliding background props along the canyon walls (scaffolding, streetlights, trees, cranes, neon signs) to give scale without adding physics cost.
80. Shift ambient lighting slightly per theme stretch (bright morning for Suburbia, golden afternoon for Downtown, warm sunset for deep distance bands) to signal escalation visually.
81. Add subtle wind-streak particles rushing past the camera that intensify with throttle speed.
82. Use material contrast and color palettes (muted matte canyon walls + vibrant saturated structures and bright emissive pickups) so targets pop instantly off the background.
83. Eliminate visible chunk pop-in at the far horizon by matching segment spawn distance to the Atmosphere haze distance and scaling new segments in smoothly.
84. Upgrade lighting to Future or tuned ShadowMap with warm directional sunlight (ColorCorrection, subtle Bloom, SunRays) so structures cast crisp shadows and have depth.

## 9. Audio, VFX & Kinesthetic Juice (85–94)

85. Add a continuous rocket thruster loop whose pitch and volume dynamically scale with throttle and drop sharply when air-braking.
86. Add a rushing wind loop tied to airspeed so high-throttle dives sound fast and intense.
87. Add distinct, crunchy material-specific impact SFX — crisp glass shatter, splintering wood crack, heavy low-end stone crumble, metallic clang on steel.
88. Pitch-escalate impact SFX with the Destruction Chain (each consecutive hit steps up a musical semitone/pentatonic note) so chaining hits feels addictive.
89. Add an unmistakable engine sputter/cough sound at ≤15% fuel so players hear the run clock without staring at the top-left corner.
90. Add an upbeat, energetic arcade background track (with a subtle mute toggle) that ducks slightly during big explosions and intensifies at high chains.
91. Add 20–35ms client-side micro-hitstop on heavy stone, explosive, and Landmark Core impacts so big hits feel weighty.
92. Add directional impact screen shake scaled by collision impulse (tiny rattle on glass, punchy thump on stone/explosives).
93. Spawn crisp world-space floating damage/Rubble popups (+120, 2x CHAIN!, CORE SMASH!) right at the point of impact, scaled larger for critical/core hits.
94. Add distinct shatter VFX per material (sparkling glass shards, wood splinters, concrete dust puffs, orange fireball + smoke ring on explosions).

## 10. Retention, Social & Polish Details (95–100)

95. Display the active Destruction Chain multiplier prominently (e.g., a bouncy 3x CHAIN! badge with a shrinking ring/bar) that shakes when incremented and shatters when dropped.
96. Add a subtle live Contract tracker toast mid-run whenever you complete one of your 3 active Demolition Contracts (e.g., CONTRACT COMPLETE: +250 Rubble!).
97. Add a quick-access SPECTATE toggle in the hub so players waiting or resting can 1-tap ride along on another player's third-person rocket camera.
98. Show live rocket track morphing in the hub and in flight (bigger thrusters for Engine, armored nose cone for Hull, glowing warhead fins for Warhead, sleek stabilizers for Guidance) so upgrades are immediately visible on the third-person rocket.
99. Add a glowing COURSE OF THE DAY launch pad in the hub showing today's top score and your personal daily rank to drive daily return visits.
100. Add a clean 3-2-1 or instant "TAP TO LAUNCH" ignition state on the launcher pad with a brief preview of the first stretch ahead so players never start a run caught off-guard.

---

**Michael's own priority note, verbatim:** "If you want to prioritize these for your very next build pass, the top 5 highest-impact fixes are: (1) Third-person rocket + trail, (11–12) fixing the zero-damage clipping & actual panel fracture, (21–22 & 33–34) fixing the 4 mobile UI overlaps, (53–57) replacing the 1-story table buildings with varied multi-story structures, and (65–68) replacing the solid yellow bar / white cylinders / raw neon cubes with readable gates, wind updrafts, and 3D pickups."

**Audio note (supervisor):** items 85–90 require sound assets. Use Roblox Creator Store / toolbox-free audio IDs already cleared for use, or synthesize placeholder-free loops from licensed-free sources available to you; if a specific sound cannot be sourced, mark the row (b) deviation with what you used instead — never ship a silent row as (a).
