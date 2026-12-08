# Fix Pass 1 — Coverage Table (Michael's 100-item playtest list, 2026-12-08)

Every row closes with: (a) implemented + verified (evidence named), (b) implemented with deviation (Michael rules), or (c) blocked (evidence why). No silent drops.

| # | Item (verbatim) | Status | Evidence / deviation / blocker |
|---|---|---|---|
| 1 | Switch to an over-the-shoulder / chase third-person camera positioned slightly behind and above the rocket so the player can judge their exact wingtip/nose clearance against structures. | open | |
| 2 | Add spring-damped camera lag so the rocket leads slightly into turns (shifting left/right in frame when steering) rather than staying rigidly bolted to screen center. | open | |
| 3 | Add subtle camera roll (banking) of 5–10° into turns so steering feels like flying an aircraft instead of sliding a box. | open | |
| 4 | Render the actual starter Bottle/Cardboard Rocket model in flight with visible fins, nose cone, and taped-on booster silhouette. | open | |
| 5 | Attach a live thruster flame & smoke trail to the rocket's tail that lengthens and brightens when THROTTLE is held and shrinks during AIR-BRAKE. | open | |
| 6 | Project a subtle 3D aiming reticle / flight-path dot ahead of the rocket's nose so players know exactly where they are going to strike in third-person perspective. | open | |
| 7 | Add a soft ground-shadow / altitude ring directly beneath the rocket on the canyon floor so players can judge how close they are to a lethal ground crash. | open | |
| 8 | Show visible hull damage on the rocket itself (sparks at <66% hull, dark smoke at <33% hull, glowing red nose after stone hits). | open | |
| 9 | Pull the camera slightly back and widen FOV (e.g., 70° → 85°) as throttle speed climbs to sell acceleration. | open | |
| 10 | Add a brief 1.5-second launch camera sweep at run start (rocket igniting on the launcher before the camera settles behind it) instead of teleporting straight into the canyon. | open | |
| 11 | Fix the zero-damage clipping bug immediately — in the recording (0:04, 0:12, 0:17), you fly straight through structures and rooftops while staying at 100% hull and 0 dmg. Verify the swept spherecast radius matches the visible rocket + camera offset. | open | |
| 12 | Unanchor and fracture struck panels on impact so hitting a glass storefront or wood roof actually blasts planks and shards outward instead of ghosting through static geometry. | open | |
| 13 | Add visible 66% and 33% crack textures/decals onto damaged wood, stone, and steel panels so partially damaged structures read mid-flight. | open | |
| 14 | Trigger structural collapse when load-bearing pillars break — right now the 2-pillar structures sit rigidly; knocking out one leg should topple the roof slab onto adjacent targets. | open | |
| 15 | Implement visible ricochet deflection when grazing stone/steel at a shallow angle, visibly kicking the rocket's heading into a new line with a spark shower. | open | |
| 16 | Add a forgiving pickup magnet sphere — at 0:07 and 0:19 you pass right next to glowing red/cyan pickups without collecting any (+0 Rubble pickups banked). | open | |
| 17 | Distinguish rooftop scrapes from lethal ground crashes so skimming the top of a building deals normal impact damage instead of silently clipping or ending the run. | open | |
| 18 | Add an explosive chain-reaction radius to red fuel/propane props so hitting them detonates nearby structures in a visible shockwave. | open | |
| 19 | Spawn debris with outward impulse + angular velocity + 2-second shrink-out lifetime so collapses look dramatic while staying under the 150 awake-part budget. | open | |
| 20 | Add a 0.25s post-impact invulnerability window per panel so a single structure doesn't double-charge hull integrity on consecutive frames. | open | |
| 21 | Fix the Roblox Topbar overlap on the Fuel bar — the Roblox menu, chat, and voice icons completely cover the left half of the orange Fuel meter. Respect GuiService:GetGuiInset() or shift the top HUD row down ~56px on mobile. | open | |
| 22 | Disable the default Roblox mobile Jump button during flight — the blue jump circle is sitting directly on top of the AIR-BRAKE button in the bottom-right corner. | open | |
| 23 | Make the Fuel, Hull, and Score HUD capsules slimmer and semi-transparent — right now the thick dark boxes eat too much of the upper viewport on a wide phone screen. | open | |
| 24 | Add icons to the top meters (a gas can/flame icon for Fuel, a shield/wrench icon for Hull, a rubble/star icon for Score) so kids read them at a glance without reading tiny labels. | open | |
| 25 | Fix the RUN SCORE display confusion — it currently shows 0 (+18 R) with an unlabeled empty gray bar next to it. Clearly separate Run Score / Rubble from the Destruction Chain timer bar, and hide the chain bar when no chain is active. | open | |
| 26 | Add a floating live distance counter (e.g., 1,532m) subtly tucked under the Score box so players feel progression every second. | open | |
| 27 | Pulse and flash the Fuel bar red at ≤20% fuel (alongside the ! indicator) with a subtle red screen-edge vignette when critically low. | open | |
| 28 | Flash the Hull bar and briefly tint the screen edges whenever you take impact damage so you feel the cost immediately. | open | |
| 29 | Remove the tiny STEER STICK text label once the player touches the stick, and make the joystick floating/dynamic on the left half of the screen so thumbs don't miss the target circle. | open | |
| 30 | Add icons and active press states to THROTTLE and AIR-BRAKE (scale down slightly, brighten border, show flame/brake icon) so you can tell when they are engaged. | open | |
| 31 | Move THROTTLE and AIR-BRAKE slightly closer to the bottom-right thumb arc with clear spacing between them to prevent accidental fat-fingering. | open | |
| 32 | Add a subtle live speed / Mach indicator (or small arc around the throttle button) so the speed difference between cruise, throttle, and air-brake is readable. | open | |
| 33 | Fix the SERVER RECORD! banner overlap — at 0:23, the orange banner collides with both the Roblox topbar and the RUN COMPLETE — FUEL EMPTY title. Anchor server callouts cleanly below the topbar inset or queue them after the modal header. | open | |
| 34 | Fix the button overlap at the bottom of the Run Complete card — FLY AGAIN and HUB / UPGRADES currently cover TOTAL RUBBLE EARNED +18 RUBBLE. Use a UIListLayout or UIPadding with AutomaticSize / UISizeConstraint so elements never overlap on 20:9 phones. | open | |
| 35 | Add a 0.5-second dramatic crash/engine-out beat before popping the Run Complete modal so the screen doesn't snap abruptly from flight to a flat box. | open | |
| 36 | Animate the Rubble payout counting up (rolling odometer effect with ticking audio) rather than dumping static text instantly. | open | |
| 37 | Highlight the biggest stat of the run (e.g., green badge for NEW PERSONAL BEST!, gold badge for MAX CHAIN 4x!, or BEST STRUCTURE HIT). | open | |
| 38 | Show active Demolition Contract progress bars directly on the run-end card (e.g., Shatter 40 Glass: 14/40) so players have an immediate reason to hit FLY AGAIN. | open | |
| 39 | Surface the 2x THIS RUN (25 R$) impulse button right next to the Rubble total whenever the player hits a standout run or new PB. | open | |
| 40 | Add a 1x EMERGENCY REFUEL (25 R$) prompt with a 3-second radial countdown before finalizing a normal run end (disabled on Course of the Day). | open | |
| 41 | Show exact next-upgrade affordability on the HUB / UPGRADES button (e.g., UPGRADE READY! with the pulsing red dot instead of a generic 1). | open | |
| 42 | Add a subtle blurred/darkened backdrop behind the Run Complete card while keeping the smoking wreck of your rocket visible in the canyon behind it. | open | |
| 43 | Add a brief nose-pitch visual response when steering up/down so altitude changes feel responsive rather than like an elevator. | open | |
| 44 | Give THROTTLE a noticeable speed burst — in the recording, forward speed feels constant and somewhat floaty from 0:00 to 0:22. | open | |
| 45 | Make AIR-BRAKE deploy visible air-brake flaps on the rocket and noticeably decelerate you so you can line up tight core shots. | open | |
| 46 | Add gentle auto-leveling when the steer stick is released so the rocket naturally stabilizes horizontally instead of drifting into the floor or walls. | open | |
| 47 | Add soft-bounce deflection on the canyon walls and ceiling with a spark/scrape effect so you never feel stuck grinding along a wall. | open | |
| 48 | Make thermal updrafts actually impart strong, readable vertical lift when you fly through them (with a quick upward whoosh and temporary altitude boost). | open | |
| 49 | Tune steering sensitivity with an exponential curve (fine precision near stick center, fast hard banking at full deflection). | open | |
| 50 | Add a small grace hover / glide-down curve when fuel hits 0% (1 second of sputtering glide before run end) so you might barely scrape into one last fuel cell or structure. | open | |
| 51 | Add optional invert-Y toggle in a tiny gear icon in the hub for players who prefer flight-stick vertical steering. | open | |
| 52 | Add haptic vibration feedback on mobile (HapticService) — light tap on glass shatter, heavy thud on stone/core, subtle rumble while holding throttle. | open | |
| 53 | Replace the repetitive 1-story "table/bus-stop" templates — almost every structure in the recording is two stubby pillars with a flat roof. Build tall, readable silhouettes (2–5 story towers, billboards, water towers, bridge arches, scaffolding). | open | |
| 54 | Vary structure heights dramatically so players actually have a reason to steer vertically (high aerial towers, mid-air catwalks, low street storefronts). | open | |
| 55 | Add recognizable architectural details — window frames, roof ledges, awnings, cross-bracing, balconies, AC units, and signage so structures read as buildings, not gray blocks. | open | |
| 56 | Visually differentiate themed stretches — Suburbia (pitched-roof houses, white fences, trees), Main Street (colorful storefronts, awnings, streetlamps), Construction (yellow steel girders, cranes, concrete slabs), Downtown (tall glass skyscrapers, rooftop spires). | open | |
| 57 | Make Glass, Wood, Stone, and Steel unmistakably distinct at 100mph — glossy bright cyan-tinted glass with mullion frames, warm planked wood with grain, chunky beveled gray brick/stone, dark riveted industrial steel with hazard stripes. | open | |
| 58 | Place obvious landmark set-pieces every ~300–400m (a giant water tower, a suspension arch, a clocktower, a fuel depot complex) to break up the rhythm. | open | |
| 59 | Add intentional "breather" clearings between dense clusters so players can read the upcoming stretch and plan their line. | open | |
| 60 | Design risk-priced pockets — e.g., put a glowing fuel cell inside a glass storefront or right behind a destructible brick wall so you have to smash through to grab it. | open | |
| 61 | Add elevated bridges and overhead arches spanning the canyon so players can choose to fly under, over, or through them. | open | |
| 62 | Highlight structural weak points / load-bearing columns with subtle visual cues (cracked masonry, yellow support beams, glowing core housings) so precision flying is readable. | open | |
| 63 | Scale up Landmark Cores into recognizable objects (red-and-white water tanks, golden bank vaults, glowing reactor orbs) instead of plain yellow neon blocks sitting on roofs. | open | |
| 64 | Ensure the first 150m teaching stretch has a wide, inviting glass archway right on the center line so a brand-new player immediately shatters something in the first 3 seconds. | open | |
| 65 | Fix the giant opaque neon-yellow horizontal bar (0:00–0:01, 0:12–0:13) — right now it looks like a rendering glitch blocking the entire screen. Turn distance gates into sleek, translucent holographic archways/ribbons with crisp floating text (PB — 1,531m or PLAYERX — 1,200m). | open | |
| 66 | Animate distance gates shattering into holographic pixels with a celebratory chime when you fly through them. | open | |
| 67 | Replace the plain translucent white cylinders (updrafts) with rising translucent wind ribbons, spinning air rings, and upward-drifting dust/leaf particles so players instantly recognize them as lift columns. | open | |
| 68 | Replace raw glowing cubes/spheres with recognizable 3D pickup models — a jerrycan/battery cell for Fuel (bright orange/green), a hexagonal energy shield for Hull/Shield (electric blue), and a spinning star/gem/rubble crate for Score Bonus (gold). | open | |
| 69 | Add gentle bobbing, spinning, and a ground beacon/halo to all pickups so they pop against structures from 150 studs away. | open | |
| 70 | Model destructible Fuel Tankers and Shield Depots as distinct props (e.g., cylindrical red-and-white hazard tanker trucks/barrels with a fuel icon, blue capacitor crates with a shield icon) instead of plain neon cubes. | open | |
| 71 | Add subtle off-screen / edge-of-screen chevron indicators when a rare Fuel Cell is just ahead on an alternate lane while your fuel is below 30%. | open | |
| 72 | Add a clean color-coded pickup collection flash (green/orange pulse on fuel grab, blue pulse on shield grab, gold burst on score pickup) with a +25% FUEL / +30% HULL world-space popup. | open | |
| 73 | Prevent pickups from spawning clipped inside solid roofs — several yellow cubes in the video sit flush/half-embedded on top of flat roofs. | open | |
| 74 | Differentiate explosive hazards (propane tanks) from Fuel Tankers clearly (e.g., bright red hazard barrels with a flame/explosion decal vs. glowing green/orange fuel cells). | open | |
| 75 | Break up the flat brown "cardboard box" canyon walls — add layered rock/cliff terraces, canyon strata, billboards, industrial pipes, or city skyline silhouettes along the canyon rim. | open | |
| 76 | Add a road/street texture to the canyon floor (asphalt, lane markings, dirt/gravel shoulders, sidewalks) — ground markings also dramatically increase the sense of speed as they rush underneath you. | open | |
| 77 | Add Roblox Atmosphere and distance fog so the far end of the canyon blends naturally into the horizon instead of abruptly terminating in a flat cyan rectangle. | open | |
| 78 | Add a stylized skybox with clouds and distant city/mountain silhouettes above the canyon walls so the world feels huge and alive. | open | |
| 79 | Add decorative non-colliding background props along the canyon walls (scaffolding, streetlights, trees, cranes, neon signs) to give scale without adding physics cost. | open | |
| 80 | Shift ambient lighting slightly per theme stretch (bright morning for Suburbia, golden afternoon for Downtown, warm sunset for deep distance bands) to signal escalation visually. | open | |
| 81 | Add subtle wind-streak particles rushing past the camera that intensify with throttle speed. | open | |
| 82 | Use material contrast and color palettes (muted matte canyon walls + vibrant saturated structures and bright emissive pickups) so targets pop instantly off the background. | open | |
| 83 | Eliminate visible chunk pop-in at the far horizon by matching segment spawn distance to the Atmosphere haze distance and scaling new segments in smoothly. | open | |
| 84 | Upgrade lighting to Future or tuned ShadowMap with warm directional sunlight (ColorCorrection, subtle Bloom, SunRays) so structures cast crisp shadows and have depth. | open | |
| 85 | Add a continuous rocket thruster loop whose pitch and volume dynamically scale with throttle and drop sharply when air-braking. | open | |
| 86 | Add a rushing wind loop tied to airspeed so high-throttle dives sound fast and intense. | open | |
| 87 | Add distinct, crunchy material-specific impact SFX — crisp glass shatter, splintering wood crack, heavy low-end stone crumble, metallic clang on steel. | open | |
| 88 | Pitch-escalate impact SFX with the Destruction Chain (each consecutive hit steps up a musical semitone/pentatonic note) so chaining hits feels addictive. | open | |
| 89 | Add an unmistakable engine sputter/cough sound at ≤15% fuel so players hear the run clock without staring at the top-left corner. | open | |
| 90 | Add an upbeat, energetic arcade background track (with a subtle mute toggle) that ducks slightly during big explosions and intensifies at high chains. | open | |
| 91 | Add 20–35ms client-side micro-hitstop on heavy stone, explosive, and Landmark Core impacts so big hits feel weighty. | open | |
| 92 | Add directional impact screen shake scaled by collision impulse (tiny rattle on glass, punchy thump on stone/explosives). | open | |
| 93 | Spawn crisp world-space floating damage/Rubble popups (+120, 2x CHAIN!, CORE SMASH!) right at the point of impact, scaled larger for critical/core hits. | open | |
| 94 | Add distinct shatter VFX per material (sparkling glass shards, wood splinters, concrete dust puffs, orange fireball + smoke ring on explosions). | open | |
| 95 | Display the active Destruction Chain multiplier prominently (e.g., a bouncy 3x CHAIN! badge with a shrinking ring/bar) that shakes when incremented and shatters when dropped. | open | |
| 96 | Add a subtle live Contract tracker toast mid-run whenever you complete one of your 3 active Demolition Contracts (e.g., CONTRACT COMPLETE: +250 Rubble!). | open | |
| 97 | Add a quick-access SPECTATE toggle in the hub so players waiting or resting can 1-tap ride along on another player's third-person rocket camera. | open | |
| 98 | Show live rocket track morphing in the hub and in flight (bigger thrusters for Engine, armored nose cone for Hull, glowing warhead fins for Warhead, sleek stabilizers for Guidance) so upgrades are immediately visible on the third-person rocket. | open | |
| 99 | Add a glowing COURSE OF THE DAY launch pad in the hub showing today's top score and your personal daily rank to drive daily return visits. | open | |
| 100 | Add a clean 3-2-1 or instant "TAP TO LAUNCH" ignition state on the launcher pad with a brief preview of the first stretch ahead so players never start a run caught off-guard. | open | |
