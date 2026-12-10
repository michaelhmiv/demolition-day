# Demolition Day — Fix Pass 5 (v2.5) — 350 items, VERBATIM from Michael (2026-12-09)

Header (his words): "Here are 350 additional, non-repeating improvements across every layer of Demolition Day—from cockpit/peripheral UX and skill-ceiling flight mechanics to mobile Luau performance, 2v2 race depth, monetization psychology, and launch engineering."

Coverage discipline (standing): every row closes (a) implemented + verified with fresh evidence, (b) implemented with a stated deviation Michael must rule on, or (c) blocked with evidence. No silent drops.

## 1. Center-Screen Reticle, Diegetic Feedback & Peripheral UX (1–25)
 * Color-shift the left Fuel reticle arc smoothly from bright orange (100–50%) to pulsing amber (49–25%) to flashing crimson (<25%) so fuel urgency reads without looking at a number.
 * Segment the right Hull reticle arc into 3 visual notches (66% and 33% tick marks) matching your rocket's smoke/spark damage thresholds.
 * Add a thin bottom-curve Air-Brake Capacitor arc directly under the reticle that only fades in while holding AIR-BRAKE or during its 2-second overheat lockout.
 * Animate a brief inward "tick" on the reticle crosshair whenever your swept spherecast registers a valid hit (classic FPS hitmarker feel, scaled larger for Cores).
 * Turn the reticle crosshair gold for 0.15s on Weak-Point / Core hits and cyan on Ricochet deflections so players instantly read what kind of hit they just landed.
 * Add a subtle translucent speed-chevron ring inside the reticle that expands outward when THROTTLE is held and contracts inward during AIR-BRAKE.
 * Show a tiny floating +15% / +25% icon pop directly beside the left Fuel arc when you collect a Fuel Cell, keeping all feedback inside the player's central focal zone.
 * Show a tiny floating shield-plus icon beside the right Hull arc when collecting a Shield Cell or triggering ABLATIVE PLATING.
 * Add a soft top-screen heat-shimmer / tunnel-vision vignette at high THROTTLE speeds (140+ m/s) that clears instantly when you ease off.
 * Add a directional impact indicator arc (brief red wedge on the left, right, top, or bottom of the reticle) showing which side of your rocket clipped an obstacle.
 * Make the rocket's own wingtip lights act as diegetic status LEDs — solid green/cyan when healthy, blinking amber at <33% hull, rapid red strobe at <15% fuel.
 * Dim non-essential HUD elements (Settings gear, Distance, Mode pill) to 45% opacity during active flight and restore to 100% only on pause/run-end.
 * Add a subtle animated "heartbeat" pulse on the Fuel arc synced to the engine-sputter audio below 15% fuel.
 * Show a crisp 1-word status stamp under the reticle for 0.6s only on high-skill events (GRAZE!, RICOCHET!, CORE BREAK!, DOMINO!) instead of cluttering the screen with full sentences.
 * Add a vertical ground-proximity ladder (3 tiny tick bars below the rocket) that only fades in when flying under 15 studs altitude, turning red at <6 studs.
 * Add a tiny magnetic-pull tether line (faint glowing dotted beam for 0.15s) from the rocket to any pickup currently being pulled by Pickup Magnet Radius.
 * Make the top-right Score pill briefly glow gold whenever you surpass your previous Personal Best score live mid-run.
 * Replace the static 5X CHAIN! bar color with a heat gradient (1X white → 2X yellow → 3X orange → 4X red-orange → 5X blazing gold-magenta).
 * Add a subtle "chain about to drop" flicker on the CHAIN! badge during the final 0.6s of the 2.5s decay window so players know to clip a panel immediately.
 * Add a compact CORE LOCK diamond bracket that smoothly snaps onto the nearest Landmark Core within 90 studs when Guidance's CORE LOCK tier is unlocked and Air-Brake is engaged.
 * Display a tiny upward-pointing green arrow beside the rocket while actively gaining altitude inside a Thermal Updraft.
 * Add a clean SHIELD READY / SHIELD BROKEN micro-icon tucked on the outer rim of the right Hull arc when ABLATIVE PLATING is equipped.
 * Show a crisp OVERHEATED! 2s red flash right inside the AIR-BRAKE button if a player drains the 3-second capacitor to zero.
 * Add a faint translucent NEXT GATE: 180m counter that only fades in when you are within 250m of a Personal Best or Friend Distance Gate.
 * Keep a strict "Max 2 Simultaneous Screen Callouts" budget in RunHudSurface.lua so no combination of Chain, Contract, Milestone, and District entry can ever overlap.
## 2. Flight Mechanics, Air-Brake Nuance & Skill Ceiling (26–50)
 * Reward "Air-Brake Feathering" — releasing AIR-BRAKE before hitting 0% capacitor starts recharge immediately with zero lockout, teaching skilled burst-braking over panic-holding.
 * Grant a brief +15% Precision Multiplier during active Air-Brake so using your precious 3-second capacitor to snipe a Landmark Core feels tactically huge.
 * Add a "Near-Miss / Close Shave" micro-bonus — skimming within 4 studs of a Stone/Steel tower without hitting it awards +10% Air-Brake Charge and refreshes your Chain timer by 0.5s.
 * Add "Dive Momentum" — pitching downward converts altitude into free speed without extra throttle fuel burn, while climbing steeply burns slightly more fuel (true energy-management physics).
 * Add "Ground-Effect Skimming" — flying steadily within 6–10 studs of the canyon floor reduces fuel burn by 8% with a cool dust wake, creating a thrilling low-altitude risk/reward lane.
 * Add an "Updraft Slingshot" — holding THROTTLE right as you exit the top of a Thermal Updraft converts vertical lift into a 1.5-second horizontal speed burst.
 * Make Ricochet angles predictable and controllable — shallow impacts (<30° off surface normal) deflect cleanly with minimal hull loss, while head-on hits (>60°) smash straight through or take full hull cost.
 * Add a 0.35s post-ricochet "Banking Window" (enhanced by Guidance's Vectored tier) where steering authority increases by +40% so players can intentionally steer bounces into a second target.
 * Reward Multi-Bounce Ricochets (DOUBLE BANK!, TRIPLE BANK!) with escalating score multipliers (1.5x, 2.25x) so the Ricochet build has a genuine highlight-reel skill ceiling.
 * Add "Glass Piercing Momentum" — shattering Glass panels with Warhead's Penetration upgrade preserves 100% velocity instead of slowing you down, letting Speed builds carve straight through glass corridors.
 * Add "Roof-Skip" mechanics — grazing a flat rooftop at a shallow angle bounces the rocket slightly upward with sparks instead of counting as a lethal ground crash.
 * Add a subtle "Stall Buffet" warning if speed ever drops near the 55 m/s Air-Brake floor (slight wing wobble + wind drop) so speed always feels physical.
 * Allow slight lateral strafe-trim while banking so threading narrow vertical gaps between twin Downtown towers feels crisp on mobile touchscreens.
 * Add a "Launch Boost Timing" mini-skill on the 1-second launch pad takeoff — tapping THROTTLE right on IGNITION! grants a free 2-second starting surge (zero fuel cost).
 * Prevent accidental ground-crash deaths during the first 3 seconds of a run by enforcing a gentle upward launch pitch out of the pad.
 * Add a "Soft Wall-Kick" — grazing the invisible canyon boundary smoothly nudges your heading 8° back toward center instead of letting you scrape indefinitely along the edge.
 * Add a "Core Pierce" bonus — destroying a Landmark Core at >130 m/s sends a shockwave straight behind it, collapsing the next structure in line.
 * Make THROTTLE ramp up over 0.35s rather than snapping instantaneously so acceleration feels weighty and jet-powered.
 * Make AIR-BRAKE deploy with a crisp 0.15s deceleration bite so short 0.5-second taps feel responsive for sudden last-second dodges.
 * Add a 0.2s input buffer on THROTTLE / AIR-BRAKE transitions so sliding a right thumb directly between the two buttons never drops an input.
 * Cap vertical pitch angles cleanly (±38°) so players can't accidentally flip upside-down or nosedive vertically into the floor in one swipe.
 * Add a "Last-Gasp Glide" pitch assist at 0% fuel that gently trims the nose slightly level so players can stretch their final 0.75s glide into a nearby fuel cell.
 * Make Fuel Cell collection instantly cancel the 0% engine-out glide with a dramatic reignition roar and +15 m/s kick (CLUTCH SAVE!).
 * Give CLUTCH SAVE! (grabbing fuel below 5% remaining) a celebratory chime and tiny Rubble bonus to highlight exciting survival moments.
 * Expose steering deadzone (0.08) and exponential curve exponent (1.6) in FlightController.lua config so fine-tuning mobile feel takes seconds.
## 3. Destruction Physics, Structural Engineering & Weak-Point Gameplay (51–75)
 * Implement "Domino Collapse" chain scoring — when a falling tower slams into an adjacent building, award DOMINO! (+1.25x) points to the player without charging any Hull integrity.
 * Add "Keystone Columns" — give multi-story buildings 1–2 clearly marked yellow-truss support columns; destroying just the keystone collapses the entire upper 3 stories at once.
 * Differentiate structural integrity by floor — ground-floor columns are thicker (Stone/Steel), while upper stories are lighter (Wood/Glass), rewarding players who choose where vertically to strike.
 * Add "Shrapnel Splash" on Steel/Stone impacts — heavy Warhead builds blast chunks forward like a shotgun, pre-cracking the building 40 studs behind it.
 * Make Glass storefronts shatter into 6–8 clean pre-cut triangular shards rather than square blocks for instant visual gratification.
 * Add "Support-Snap" delay (0.12s) before an upper slab drops with a creaking groan SFX so players actually see the structure give way in their peripheral vision.
 * Make Wood structures splinter along directional grain (long plank debris spinning outward) while Stone breaks into chunky polygonal rubble blocks.
 * Add "Chain-Reaction Propane Lines" — place 2–3 propane barrels spaced ~25 studs apart along a construction scaffold so hitting the first triggers a rapid BOOM → BOOM → BOOM cascade.
 * Make Propane explosions briefly push nearby airborne debris outward for cinematic shockwave readability.
 * Ensure Propane blast radius never damages the player's Hull if they triggered it from a safe glancing angle, rewarding clever explosive routing.
 * Add "Pressurized Water Towers" as a distinct Landmark Core — smashing the tank bursts a cool translucent blue water-splash particle cloud and washes out the wood stilts underneath.
 * Add "Bank Vault Cores" in Downtown — armored outer shell (requires high speed or Ram build to crack open) concealing a gleaming gold-bar core burst inside.
 * Add "Rooftop Billboard Frames" — thin, low-hull-cost structures mounted high on Downtown roofs that shatter cleanly for easy high-altitude Chain extensions.
 * Add "Suspended Crane Loads" in Construction — snapping a single crane cable drops a massive concrete slab straight through the building below for a free zero-hull collapse.
 * Add "Shatter-Through Skybridges" — glass-walled skybridges spanning high across Downtown avenues that reward high-altitude flight lines with an effortless 3-hit chain burst.
 * Apply Warhead's IGNITION DoT visibly — ignited wood buildings emit rising flames and pop bonus BURN +15 RBL ticks behind you for 2 seconds, keeping your Chain alive briefly!
 * Make Steel girders spark violently and deflect low-Warhead rockets instead of letting starter rockets phase through or die silently.
 * Enforce a strict 0.3s per-structure impact cooldown in DamageModel.lua so flying through a multi-panel truss bridge never triple-charges Hull in consecutive frames.
 * Add a subtle "Pre-Cracked" visual state on naturally weathered Construction/Downtown ruins so observant pilots spot cheap demolition targets from afar.
 * Ensure falling debris never blocks the player's forward flight hitbox — once a panel is broken/unanchored, assign it to a Debris CollisionGroup that never collides with the rocket.
 * Ensure Debris CollisionGroup parts don't collide with each other (only with the canyon floor) to cut mobile physics solver CPU load by ~60%.
 * Add subtle angular drag to tumbling debris so planks settle naturally on the road instead of jittering endlessly.
 * Cap debris bounce restitution to 0.25 so stone rubble thuds heavily onto asphalt instead of bouncing like rubber balls.
 * Add a clean "Structure Cleared!" bonus when you destroy ≥75% of a single multi-part building's mass in one pass.
 * Sync structural collapse seeds deterministically so in 2v2/FFA races, trailing players see the exact same clean gap punched through a building by the leader.
## 4. Procedural Canyon Design, Set-Pieces & Pacing Grammar (76–100)
 * Introduce explicit "Split-Lane Forks" every ~350m — left lane = low-risk glass + Shield Cell; right lane = heavy stone corridor guarding a high-value Core + Fuel Tanker.
 * Add "Slalom Gate" stretches — alternating left/right tower clusters with glowing Sky Bonus Rings weaving between them to reward high-Guidance Speed builds.
 * Add "Over/Under Highway Interchanges" — fly over the deck for an unobstructed high-speed Sky Ring line, or dive under the deck for a tight, high-payout pillar-collapse tunnel.
 * Add a signature "Suburbia Cul-de-Sac" set-piece — a wide cluster of pitched-roof houses around a central water tower core with a clean glass-fence approach.
 * Add a signature "Main Street Clocktower Square" set-piece — a tall central brick clocktower flanked by colorful awning storefronts and a hidden fuel cell in the archway.
 * Add a signature "Construction Refinery" set-piece — twin crane booms and a 3-tank propane chain-reaction depot that can wipe the whole block in one shot.
 * Add a signature "Downtown Twin Skybridge" set-piece — two massive glass skyscrapers linked by 3 stacked glass skybridges (low, mid, high) for an iconic cinematic smash.
 * Add a signature "Suspension Bridge Crossing" set-piece (matching your Races thumbnail!) — a long steel truss bridge over a canyon gorge with Fuel/Shield beacons lined down the deck.
 * Enforce a "Sightline Rule" in CanyonGenerator.lua — never place a tall opaque tower directly in front of a Fuel Cell or Updraft within 60 studs, so players always have ≥1.0s to read and react.
 * Introduce Distance-Band Visual Escalation — Band 1 (0–750m) bright morning; Band 2 (750–1,500m) crisp midday; Band 3 (1,500–2,500m) golden afternoon; Band 4 (2,500–4,000m) dramatic amber sunset; Band 5 (4,000m+) twilight neon city.
 * Add a "Breather Valley" after every Landmark Set-Piece — 120m of open forest/skyline road with 1 Updraft and 1 clearly visible pickup choice so intensity rises and falls like a great arcade track.
 * Vary corridor width slightly by theme — Suburbia slightly wider and forgiving; Downtown tighter and taller to amplify vertical claustrophobia and speed.
 * Add subtle vertical elevation undulations (gentle downhill drops and uphill rises in the canyon road) so the horizon feels dynamic instead of a ruler-flat plane.
 * Ensure Updrafts always lead to something worthwhile — place a high-altitude Sky Bonus Ring, glass skybridge, or rooftop Core directly along the exit trajectory of every Thermal Updraft.
 * Ensure Fuel Tankers sit on readable "risk-priced" sidelines rather than dead-center, forcing players to deliberately bank off the main line to refuel.
 * Add "Moving Props" in Band 3+ (e.g., slowly swinging crane wrecking balls or drifting industrial drones — purely deterministic math, zero physics cost) to spice up deep runs.
 * Prevent consecutive repeats of the exact same pickup lane (e.g., 4 Fuel Cells in a row all on the far-left edge) so players weave smoothly across the full corridor.
 * Add painted directional chevrons on the canyon road leading into major Set-Pieces (>>> LANDMARK AHEAD >>>) to build anticipation.
 * Add "Rubble Mileposts" on the roadside every 250m so players constantly feel distance ticking past in their peripheral vision.
 * Give each theme stretch distinct roadside foliage/props — Suburbia (pines, mailboxes, picket fences), Main Street (lampposts, benches, parked sedans), Construction (barricades, dumpsters, girders), Downtown (bus stops, billboards, subway entrances).
 * Ensure no two Landmark Cores ever spawn within 100 studs of each other so each Core smash feels like a punctuated highlight rather than noisy spam.
 * Add a "Deep-Band Steel Gauntlet" archetype (Band 4+) — narrow gaps between riveted steel frames where only Ram builds can brute-force through while Speed/Guidance builds must thread the needle.
 * Add a deterministic "Daily Course Twist" tag (e.g., Glass Rush, Skybridge Alley, Tanker Canyon, Wind Tunnel) that subtly biases that day's shared seed toward a fun signature archetype.
 * Validate in generator_quality.spec.lua that every segment has at least 1 collision-free "safe flight tube" of ≥18 studs diameter so no RNG seed ever spawns an unavoidable wall.
 * Render a subtle distant landmark silhouette (e.g., a giant bridge or downtown skyline spire) looming ahead in the fog 400 studs before you enter that stretch.
## 5. Four-Track Build Identity, Synergies & Loadout Depth (101–125)
 * Introduce 4 equippable "Specialization Cores" (1 active per Loadout) so maxed players still fly genuinely different rockets:
   * Marathon Core (Endurance): +20% Fuel Cell restore, +15% Updraft lift, slower high-band fuel burn.
   * Battering Core (Ram): -30% Stone/Steel hull cost, +35% Splash radius, heavier forward shrapnel.
   * Pinball Core (Ricochet): +2 max bounces, +50% Ricochet damage, faster post-bounce steering window.
   * Interceptor Core (Speed): +20% Top Throttle speed, faster Air-Brake recharge (20s vs 30s), +25% Sky Ring bonus.
 * Add Cross-Track Synergy Badges when you level specific track pairs (e.g., Engine + Guidance ≥ Lv10 unlocks "Slipstream": +10% efficiency at high speed; Warhead + Hull ≥ Lv10 unlocks "Juggernaut": shattering stone restores +5% Air-Brake).
 * Make Engine's Afterburner visually dramatic — glowing blue-white shock diamonds trailing the nozzle whenever holding Throttle at full speed.
 * Make Engine's Thermal Surge visually unmistakable — flying through an Updraft wraps the wings in bright cyan airflow ribbons for 3 seconds.
 * Make Hull's Ablative Plating regenerate once per 1,000m traveled (instead of only once per run) with a clear recharge chime, rewarding deep survival without making you invincible.
 * Cap Hull's Nano-Hull Patch regen strictly to +0.5% / sec ONLY while flying above 90 m/s (zero regen during Air-Brake or slow gliding), eliminating passive crawl-healing.
 * Make Warhead's Shockwave recharge every 5x Chain milestone (e.g., every 10th hit at 5x Chain) so aggressive play keeps triggering satisfying pulse waves.
 * Make Guidance's Vectored tier visibly articulate the rocket's rear fins as you steer left/right/up/down in third person.
 * Add a "Build Archetype Label" automatically calculated in the Garage based on your current track distribution + Core (e.g., Heavy Rammer, Pinball Striker, Long-Haul Cruiser, Mach Interceptor) and display it on your Hub pad plaque!
 * Add a clean Radar / Spider Chart (or 4-bar visual profile) in the Garage showing your rocket's relative ENDURANCE / ARMOR / FIREPOWER / AGILITY shape at a glance.
 * Allow players to test-fire their Garage Loadout in a 1-tap TEST FLIGHT directly from the Garage and return right back to the Garage on run-end if desired.
 * Add an "Upgrade Recommendation" subtle shimmer on the cheapest high-value track upgrade for brand-new players during their first 5 runs.
 * Ensure each of the 4 tracks has clear, non-overlapping visual fittings on the 3D rocket so anyone in the hub can tell a Ram build from a Speed build in 1 second.
 * Add a Tier 5 "Prestige / Apex" visual rocket evolution unlocked after your first CONDEMN, giving prestiged players an unmistakable trophy chassis.
 * Add +2 Max Track Levels per Condemn Prestige (e.g., Condemn 0 = Lv15 cap, Condemn 1 = Lv17 cap, Condemn 2 = Lv19 cap) so prestiging unlocks real new upgrade horizons.
 * Add a "Compare Loadouts" quick-view when tapping between BUILD 1, BUILD 2, and unlocked Extra Loadout Slots.
 * Save Equipped Cosmetics (Skin, Trail, Shatter FX, Horn) per Loadout so your Ram build can wear Hazard Stripe + Fire while your Speed build wears Chrome Stealth + Plasma.
 * Display each track's next Qualitative Tier Behavior name and icon directly on the track tab if you are within 2 levels of unlocking it.
 * Add a crisp "Build Tip" 1-liner on each Specialization Core (e.g., "Best for smashing through Downtown Stone & Steel").
 * Verify in balance.lua that every single upgrade level gives a perceptible stat delta — eliminate "dead levels" where rounding makes an upgrade look like +0.
 * Add a "Total Rocket Power / Tier Rank" badge displayed on Hub Launch Pads and Podiums so upgrading feels socially visible.
 * Ensure Loaner Builds (Daily Course & Equalized Races) let players pick which of the 4 Specialization Cores they want right before launching, adding strategic variety to level-playing-field modes!
 * Show a sleek 1-second "Rocket Evolution!" celebration modal with a spinning 3D reveal whenever your rocket evolves from Tier 0 → Tier 1 → Tier 2 → Tier 3 → Tier 4.
 * Allow free unlimited swapping of unlocked Specialization Cores in the hub/garage so players experiment freely.
 * Add a subtle animated blueprint grid background behind the Garage's 3D ViewportFrame to give it a crisp aerospace workshop aesthetic.
## 6. Shared-Course Races (2v2, FFA, Party & Bot AI) Depth (126–150)
 * Give AI Practice/Backfill Bots distinct personalities and loadouts — Bot_Bulldozer (flies center Ram lines), Bot_Ace (chases Sky Rings & Fuel), Bot_Ricochet (banks through side towers), so bot races feel genuinely dynamic.
 * Give AI Bots realistic imperfections (occasional missed pickups, hull wear, fuel drain) scaled gently to the player's bracket so races stay close and exciting without cheating.
 * Add a "2v2 Team Combo" bonus — if Teammate A cracks a Landmark Core and Teammate B smashes it within 2 seconds, award both players a TEAM ASSIST! (+25%) callout.
 * Add a "First-Blood Bonus" (+150 score) to whichever racer destroys the very first Landmark Core of a Race to ignite immediate off-the-line aggression.
 * Add a massive checkered 2,000m FINISH ARCH with fireworks for Sprint Races, and a 15 SECONDS LEFT! final-stretch heartbeat audio cue for 90-second Score Blitz races.
 * Show a crisp "Drafting / Slipstream" faint wind visual if you fly directly behind a leading racer's trail (purely visual/minor +5% efficiency, no collision griefing) to heighten the feeling of racing together.
 * Add a live "Rival Ahead / Behind" directional pip along the top/bottom edge when another racer is within 80 studs of you in the canyon.
 * Highlight the current 1st-place racer in the canyon with a small golden crown icon above their rocket so everyone knows who to hunt down.
 * Add a "Destroyed Building Ghost Outline" — when a rival claims a structure ahead of you, briefly flash a faint team-colored outline on its wreckage so you instantly know why that building is already broken.
 * Give Per-Player Tanker Refill Orbs (8s lifetime) an unmistakable pulsing lime-green beacon + "REFILL ORB!" micro-icon so trailing racers never miss them.
 * Add a QUICK JOIN RACE button on the Hub HUD that glows green whenever any player in the server steps onto the Race Pad (1/4 IN QUEUE — TAP TO JOIN!).
 * Support seamless 1v1 Duels — if only 2 players queue and don't want bots, let the host start an instant 1v1 Head-to-Head Demolition Duel.
 * Add a 3-second pre-race "Grid Flyover" camera pan showing all 2–6 rockets lined up side-by-side on the starting gantry before 3-2-1-GO!.
 * Display each racer's Rocket Skin & Trail clearly on the Race Podium (3D rockets hovering behind the 1st/2nd/3rd avatars on the results screen).
 * Award distinct Race Superlatives on the Podium (MOST CORES STOLEN, LONGEST CHAIN, FUEL MASTER, MVP) so even 2nd/3rd place players get a shoutout.
 * Add a "Race Rating / Division Badge" (Bronze → Silver → Gold → Platinum → Demolition Ace) earned from FFA/2v2 podium finishes, displayed on your hub nameplate.
 * Add a COPY PARTY CODE / INVITE ALL HUB button in the Race Lobby modal for effortless mobile party formation.
 * Automatically balance 2v2 teams by Race Rating / Rocket Tier when using Open Builds so matches stay competitive.
 * Add a 5-second REMATCH VOTE bar (3/4 READY) on the Race Podium so lobbies stay together for 4–5 consecutive races.
 * Keep Race Podium Rubble payouts strictly competitive with Solo Runs (normal run Rubble + generous 1st/2nd/3rd placement bonus) so playing multiplayer never feels slower for progression.
 * Add a SPECTATE TEAMMATE auto-camera if you crash early in 2v2 so you can immediately cheer on your partner for the final 20 seconds.
 * Add 4 one-tap Quick-Chat Reactions (NICE!, BOOM!, GG!, REMATCH!) on the Race Podium (100% safe preset strings, zero chat-filter friction). [emoji prefixes in the original: fire, explosion, handshake, repeat]
 * Add a "Weekly Race Wins" board right inside the Hub Leaderboard Plaza.
 * Prevent late-joining players from stalling an active Race countdown — lock the grid at T-3s and seat late joiners into the next queue cleanly.
 * Add a subtle team-colored HUD border accent (thin 2px Red or Blue edge glow on the Standings Pill) during 2v2 matches.
## 7. 3D Social Hub, Spatial Storytelling & Community Hooks (151–175)
 * Add a live "Hub Launch Bay Takeoff" animation — when any player in the hub hits Launch, their physical pad rocket ignites with smoke and streaks out over the canyon overlook for 2 seconds so the hub always feels bustling.
 * Add an interactive "Target Practice / Mini-Dummy" prop in the hub (a harmless spring-loaded cardboard house you can tap/bump) for kids idling while waiting for friends.
 * Add a "Server King Throne / VIP Lounge Pad" overlooking the canyon with a golden railing and telescope viewpoint.
 * Display the active SERVER DESTRUCTION co-op milestone physically as a giant glowing neon tower/thermometer next to the Jumbotron that erupts with confetti and siren lights when hitting 50,000.
 * Add a "Hall of Records" wall showing your own personal lifetime stats (Total Buildings Smashed, Total Distance, Best Chain, Races Won, Condemn Level) on a crisp 3D display board.
 * Add subtle animated clouds and distant circling birds/blimps in the Hub skybox (zero-collision decorative meshes) so the outdoor launch base feels alive.
 * Add a glowing DEMOLITION BLIMP floating above the Hub displaying the current #1 Server King's username (KING: @sportfolio) across its side LED banner!
 * Add a warm sunset/daylight lighting polish in the Hub with crisp shadows from the launch gantries and subtle lens sun-rays over the canyon overlook.
 * Place a physical DAILY REWARD glowing supply drop crate right next to spawn with a floating green arrow when claimable.
 * Place a physical CONTRACTS mission board near the Garage Hangar with pinned paper/holo cards showing your 3 active contracts.
 * Add a "Rocket Inspection" ProximityPrompt on other players' Launch Pads so you can walk up to a friend's rocket, see their exact build (RAM BUILD • TIER 4 • CONDEMN 2), and tap COPY LOADOUT STYLE.
 * Add a Hub PHOTO SPOT backdrop (styled with the DEMOLITION DAY logo and your rocket behind you) for players taking Roblox screenshots with friends.
 * Add subtle celebratory fireworks over a player's Launch Pad whenever they return to the hub after setting a new Personal Best or unlocking a new Rocket Tier.
 * Add a Hub FRIEND BONUS glowing link beam or icon when a Roblox friend joins your server (+15% RBL ACTIVE WITH @Friend!).
 * Replace generic hub walkways with crisp asphalt roads, painted crosswalks, and concrete curbs leading cleanly from Spawn to every station.
 * Add glowing chevron floor arrows that light up only during Session 1 guiding a brand-new player from Spawn → Launch Pad → Garage Hangar after Run 1.
 * Keep the Hub compact (walk time ≤6 seconds between any two stations) so players never feel like they're jogging across an empty map.
 * Add a 1-tap TELEPORT TO... shortcut via the left HUD icons (tapping GARAGE, SHOP, or RACES opens the UI immediately from anywhere in the hub—no mandatory walking).
 * Add subtle hydraulic steam puffs and blinking runway lights along the edge of the Canyon Overlook launch pads.
 * Add a "Recent Big Runs" ticker tape scrolling smoothly across the bottom of the Hub Jumbotron (@Alex hit 3,120m! • @Sam smashed 14 Cores!).
 * Make the Hub CONDEMN station a dramatic glowing demolition plunger / detonator pedestal that physically slams down with an explosion animation when you prestige!
 * Add seasonal/event hook slots in HubBuilder.lua (banner poles, sky color preset, hub bunting) so Week 2/Week 4 live-ops updates visually transform the hub in minutes.
 * Ensure the Hub spawn pad never spawns two players directly on top of each other (use a 10-point radial spawn ring facing the Podium & Overlook).
 * Add a clean INVITE FRIENDS button using Roblox's native SocialService:PromptGameInvite() right next to the Friend Bonus badge.
 * Keep Hub ambient music slightly calmer and groovier than the high-energy flight track, crossfading smoothly when you launch and return.
## 8. Cosmetics, Visual Customization & Collection Psychology (176–200)
 * Add "Nose Art / Decals" as a lightweight cosmetic slot (Shark Teeth, Flaming Skull, Lightning Bolt, Bullseye, Starburst, Caution Stripes) that stamps cleanly onto any Rocket Tier.
 * Add "Custom Explosion / Wreck Styles" (Pixel Shatter, Golden Fireworks, Plasma Implosion, Comic Confetti, Toxic Smoke) that play when your rocket crashes or smashes a Core.
 * Add "Hub Launch Pad Skins" (Gold VIP Pad, Neon Cyber Pad, Magma Crater Pad, Checkered Racing Pad) for hub flex.
 * Add "Distance Gate Styles" so your Personal Best gate in other players' canyons uses your equipped theme (Gold Holo, Cyber Grid, Flame Arch, Rainbow Prism).
 * Add a "Cosmetic Collection Progress" bar (12 / 36 COLLECTED) with free milestone rewards at 5, 15, and 25 owned items to reward collectors.
 * Give every Rocket Skin distinct PBR / SurfaceAppearance or layered material contrast (e.g., brushed Metal fuselage + SmoothPlastic racing stripes + glowing Neon vents + tinted Glass cockpit canopy).
 * Ensure SOLID GOLD skin has subtle dark-carbon trim and metallic sheen so it looks like a luxury trophy instead of a flat yellow crayon.
 * Ensure LAVA / MAGMA skin has dark cracked obsidian armor plates with glowing orange fissures underneath.
 * Ensure CHROME STEALTH skin has matte-black carbon wings with reflective silver-chrome nose and cyan vent lines.
 * Ensure SHARK MOUTH skin has olive/gray fighter-jet paneling with crisp painted shark teeth along the nose cone.
 * Add a "Randomize Equipped Cosmetics" toggle for players who own 5+ skins/trails and want a fresh look every run.
 * Add free "Mastery Skins" earned strictly through gameplay — e.g., Glass Breaker (1,000 glass panels), Core Hunter (250 cores), Race Ace (10 race wins), Condemn Legend (Condemn Lv3).
 * Display a tiny "Rarity Shine" sweep animation across Epic/Legendary/Mythic cards in the Cosmetic Shop.
 * Show "Equipped by X% of Top Pilots" or "POPULAR!" badges on top-performing shop cosmetics.
 * Allow previewing any Rocket Skin directly on your current morphed rocket build inside the Shop Preview modal so players see exactly how it looks with their thrusters and armor.
 * Add a "Combo Bundle" discount on the Daily Rotating Pedestals (e.g., matching Skin + Trail + Shatter FX bundled at 20% off individual Robux prices).
 * Add distinct thruster flame colors tied to Trails (Plasma Trail → electric cyan nozzle flame; Magma Trail → deep crimson-orange flame; Rainbow Trail → cycling prism flame).
 * Add custom "Chain Level-Up" audio stingers tied to equipped Audio Packs (e.g., Sci-Fi pack plays synth arpeggios on 2x→5x; Airhorn pack plays brass stabs).
 * Let VIP Pass owners equip an exclusive animated VIP chat tag + gold launch pad trim + daily Rubble bonus chest.
 * Give Condemn Prestige levels escalating visual Rocket Auras — Lv1 subtle gold sparks, Lv2 orbiting plasma rings, Lv3 fiery wingtip halos, Lv5 prismatic lightning arcs.
 * Ensure every Comic Shatter FX (BOOM!, KABOOM!, CRUNCH!, POW!) uses crisp custom high-res transparent PNG assets with bold ink outlines and radial speed lines.
 * Add a "Cosmetic Gift Wrap" animation when a friend gifts you a skin or trail in the hub (a falling supply crate you tap to open!).
 * Keep all Shop Preview ViewportFrames running at a smooth 30–60 FPS with clean WorldModel physics/animation and proper cleanup on modal close.
 * Add a "Wishlist / Pin" or "Next Milestone Skin" tracker so free players always have a cosmetic goal they are chasing.
 * Guarantee zero stat differences on all cosmetics with an automated unit test verifying equipped cosmetics never alter RunCore or DamageModel outputs.
## 9. Monetization Optimization, Conversion Funnel & Pricing Craft (201–225)
 * Time the One-Time Starter Pack (R$59) popup cleanly — trigger it once right after completing Run 3 (when the player understands the loop and has bought 1–2 upgrades), never on Run 0 spawn.
 * Include a clear "3X VALUE!" visual breakdown on the Starter Pack showing all 4 items side-by-side (Hazard Stripe Skin + Flame Trail + 30m 2x Rubble + Scaled Rubble Bundle).
 * Make 2x THIS RUN (R$25) feel genuinely exciting — trigger it only on new Personal Bests or runs >1.5x your 5-run rolling average, and animate the Rubble number doubling live (+1,278 → +2,556 RBL!) on purchase.
 * Add a "Near-Miss Personal Best" copy hook on Emergency Refuel (R$25) — if the player crashes within 300m of their PB or a Distance Milestone, dynamically display "Only 180m from 2,500m Milestone! Continue?".
 * Guarantee the 1.5s post-Continue invulnerability bubble + clear 60-stud forward debris sweep when a player buys Emergency Refuel so they never feel cheated by an instant re-crash.
 * Price the 2x Rubble Pass at R$249 with a prominent "LAUNCH WEEK SALE: R$149" strikethrough to anchor value immediately.
 * Add a 2x Rubble (30 Min) consumable boost (R$39) in the Shop for players who don't have R$149 for the permanent pass yet.
 * Add a Server-Wide 2x Rubble Frenzy (15m • R$129) thank-you mechanic — let other players in the hub tap a "THANK @Player!" toast button that fires confetti and gives the buyer a tiny +10 RBL social pop per thank-you.
 * Scale all Robux Rubble Packs dynamically (Small = 10x avg run • R$19, Medium = 30x • R$49, Large = 85x • R$119, Mega = 250x • R$299) and display the exact Rubble amount clearly using the new Rubble brick icon.
 * Add a subtle "Best Value" gold ribbon on the Large / Mega Rubble Pack and "Most Popular" cyan ribbon on Medium.
 * Ensure Extra Loadout Slots (R$119) clearly advertises its synergy with Specialization Cores ("Save Ram, Speed, Ricochet & Endurance builds for 1-tap swapping!").
 * Add a PASSES OWNED green checkmark badge on already-purchased Game Passes so players never see dead buy buttons.
 * Support MarketplaceService.PromptGamePassPurchaseFinished live refresh — buying 2x Rubble Pass or VIP applies immediately in the current session without requiring a rejoin.
 * Handle ProcessReceipt idempotently with a ring buffer of processed PurchaseIds stored in ProfileStore so a player can never be charged twice or lose a paid Rubble Pack on disconnect.
 * Log every Robux funnel step to AnalyticsService (PromptShown → PromptClicked → PurchaseCompleted / PurchaseCanceled) so you can see exactly which offers convert and which don't.
 * Add a clean "Creator Code / Support a Creator" slot inside Redeem Codes if you ever partner with Roblox YouTubers/TikTokers for launch traffic.
 * Ensure no Robux popup ever interrupts active flight (except the intentional run-end Emergency Refuel choice).
 * Keep all Robux purchase buttons visually uniform — bright emerald or vibrant purple gradient, crisp white Robux icon + bold price, zero ambiguity.
 * Add a "VIP Daily Bonus" glowing indicator on the Hub HUD for VIP Pass holders so they feel recurring value every single day they log in.
 * Add a "Frenzy Extension" prompt ("+15m More Frenzy • R$129") with 60 seconds left on an active Server Frenzy when the hub is full of hyped players.
 * Offer a 1-time "First Condemn Celebration Bundle" (R$79) right after a player hits Condemn Lv1 (exclusive Prestige Trail + 30m 2x Rubble to rocket through their first prestige run).
 * Never gate core gameplay modes (Daily Course, 2v2 Races, FFA Races, Condemn, Contracts) behind Robux — keep 100% of gameplay free so CCU and word-of-mouth grow fast.
 * Verify Roblox regional pricing / price optimization compatibility by always displaying live GetProductInfo prices rather than hardcoded strings.
 * Add a crisp "Purchase Restored / Applied!" toast whenever a player rejoins with owned passes or completes a dev product.
 * Include an automated SelfTest verifying ProcessReceipt returns Enum.ProductPurchaseDecision.PurchaseGranted ONLY after ProfileStore mutates cleanly, and NotProcessedYet on transient errors.
## 10. Retention Loops, Contracts, Daily Course & Live-Ops Readiness (226–250)
 * Expand the Demolition Contract pool to 18+ varied objectives (Shatter 30 Glass, Smash 3 Water Towers, Trigger 2 Domino Collapses, Perform 3 Ricochets, Ride 4 Updrafts, Fly through 5 Sky Rings, Reach 5x Chain, Finish 1 FFA/2v2 Race, Beat 1,500m, Grab 6 Fuel Cells).
 * Ensure the 3 active Contracts always span 3 different difficulty tiers — Slot 1: Easy (1 run), Slot 2: Medium (2–3 runs), Slot 3: Stretch/Social (3–5 runs or 1 Race).
 * Add a "Weekly Mega-Contract" (e.g., Demolish 500 Structures or Reach 15,000m Cumulative Distance) paying a huge Rubble burst + free exclusive cosmetic crate.
 * Add a "7-Day Login Streak" popup on first daily join with clear visual Day 1–7 tiles, escalating Rubble/boost rewards, and a free exclusive Day-7 Rocket Skin (with a 24-hour grace buffer so kids don't rage-quit over a missed hour).
 * Make the Daily Course feel like an event — display a unique generated name ("CANYON #142 — SKYBRIDGE GAUNTLET"), live global player count ("412 Pilots Flew Today"), and your percentile rank ("Top 8% Today!").
 * Add Bronze / Silver / Gold Daily Course Target Medals (e.g., 1,000m = +150 RBL, 2,000m = +400 RBL, 3,500m = +900 RBL + Gold Daily Flair) so even non-top-10 players have exciting daily targets to chase.
 * Save and display your own Personal Best Ghost on Normal Runs (optional toggle in Settings: SHOW PB GHOST: ON/OFF) so you can race your own previous record!
 * Add a "Comeback Welcome Bonus" if a player returns after ≥3 days away ("Welcome Back! Free 10-Min 2x Rubble Boost!") to rescue lapsing D7 players.
 * Add Roblox Event / Update Countdown signage in the Hub ("NEXT UPDATE IN 5 DAYS: VOLCANO CANYON!") to drive weekend return visits.
 * Add an in-game "What's New" compact changelog card shown once per version bump (max 3 bullet points + "CLAIM +100 RBL UPDATE GIFT!").
 * Wire Roblox's native BadgeService to 10 meaningful badges (First Flight, First Upgrade, 5x Chain Master, 1,000m Pilot, 5,000m Legend, First Race Win, First Condemn, Core Destroyer, Daily Course Gold, Server Frenzy Hero).
 * Add a "Group Member Perk" (+10% Rubble or free "Railside Studio" nose-art decal) for joining your Roblox Group (Railside Studio) to build a reusable community across future games.
 * Add a "Favorite & Like Goal" board in the Hub (e.g., "1,000 Likes → New Redeem Code Unlocked!" — strictly compliant with Roblox rules, never gating gameplay behind likes).
 * Ensure NEXT MILESTONE on Run Complete always points to an achievable next step (e.g., 500m → 1,000m → 1,750m → 2,500m → 4,000m → 6,000m → 10,000m) and never gets stuck on a single distant cap.
 * Add a "Personal Records" tab in the Hub tracking per-theme bests, highest single-structure hit, longest 5x Chain duration, and fastest 1,000m split.
 * Build a config-driven LiveEvents.lua table so you can flip on a "Weekend 2x Rubble", "Glass Madness", or "Low-Gravity Updrafts" event with one flag change.
 * Pre-stage Update #1 ("Industrial Volcano Stretch + 2 Skins + 3 Contracts") in a clean feature-flagged module so Week 2 ships smoothly.
 * Pre-stage Update #2 ("Boss Mega-Core Event + 2v2 Ranked Seasons") for Week 4.
 * Add a subtle "Session Goal" nudge if a player is 1 upgrade away from evolving their Rocket Tier ("Only 120 RBL away from Tier 2 Rocket!").
 * Keep Daily Course attempts 100% unlimited and add a 1-tap RETRY DAILY COURSE button alongside BACK TO NORMAL RUNS so players grind the daily seed without getting trapped.
 * Award a small daily "Participation Streak" badge for flying Course of the Day 3 days in a row.
 * Add a "Friend Beat Your Record!" notification toast on login when a Roblox friend surpassed your distance while you were offline.
 * Ensure Redeem Codes support expiration dates, max redemptions, and cosmetic rewards (not just Rubble).
 * Log D1/D7 retention cohorts by first-run outcome (completed_run_1, bought_upgrade_1, tried_race, tried_daily_course) to pinpoint exact drop-off levers.
 * Keep the Run-End → Fly Again transition under 1.2 seconds total—speed of retry is the single strongest predictor of session length in endless runners.
## 11. Mobile Performance, Memory Hygiene & Network Efficiency (251–275)
 * Pre-warm a SegmentPool of reusable road slabs, exterior hill/tree clusters, and skyline facades at client join so zero Instance.new() calls happen for scenery mid-flight.
 * Use workspace:BulkMoveTo() when repositioning pooled canyon segments, bobbing pickups, and exterior tree clusters—dramatically faster than setting .CFrame individually in a Lua loop.
 * Move pooled unused parts to CFrame.new(0, -10000, 0) instead of toggling .Parent = nil / .Parent = workspace, avoiding expensive Roblox replication/rendering tree rebuilds.
 * Compress steering/throttle network updates — send client flight intent as quantized int8 / buffer packets at 15–20 Hz (or only on delta change) instead of 60 Hz uncompressed Lua tables.
 * Use UnreliableRemoteEvent for high-frequency visual telemetry (steering intent, ghost waypoints, rival rocket transforms, cosmetic debris shatters) and reserve reliable RemoteEvent strictly for scoring, pickups, run-end, and economy!
 * Throttle rival rocket transform broadcasts in Races to 15 Hz and smoothly interpolate/extrapolate on receiving clients (CFrame:Lerp with velocity lead) for silky-smooth multiplayer visuals at tiny bandwidth.
 * Enable StreamingEnabled thoughtfully OR keep custom deterministic chunk streaming strictly synced with FieldBuilder.lua so mobile RAM stays under 600 MB.
 * Use Part.CollisionFidelity = Enum.CollisionFidelity.Box on all decorative MeshParts and Hull on complex rocket meshes to minimize physics memory.
 * Set RenderFidelity = Enum.RenderFidelity.Performance on distant exterior trees and skyline silhouettes.
 * Replace stacked transparent Beam / Part layers on Updrafts with a single lightweight scrolling Texture cylinder or 2-segment Beam helix to prevent mobile GPU alpha-overdraw.
 * Ensure every Tween created in EffectsController.lua and RunHudSurface.lua is explicitly :Destroy()ed on .Completed (or reused) to stop slow memory leaks over 30-minute sessions.
 * Audit every RBXScriptConnection per run using a lightweight Maid / Trove cleanup utility so run-end guarantees zero leaked Heartbeat / RenderStepped / Touched listeners.
 * Avoid string concatenation inside RenderStepped — only update TextLabel.Text when the rounded integer value (distance, speed, fuel%, hull%, score) actually changes!
 * Cache UIGradient, UIStroke, and Color3 constants at module load instead of allocating new ColorSequence / UDim2 objects every frame.
 * Disable Lighting.EnvironmentDiffuseScale / heavy reflection updates on GRAPHICS: LOW mode for older Android devices.
 * Cap active PointLight / SurfaceLight instances in flight to max 4 (rocket thruster + nearest explosion) — dynamic lights on every pickup or core tank mobile frame rates.
 * Use ContentProvider:PreloadAsync() on your core UI PNG icons, shatter starbursts, and impact SFX during the initial 1-second load so the first glass shatter never stutters.
 * Batch multi-panel server break broadcasts in Races into a single per-heartbeat array packet instead of firing 12 separate RemoteEvents when a rocket smashes a tower.
 * Use table.create() for fixed-size segment, debris, and waypoint arrays in CanyonGenerator.lua and RunCore.lua to avoid Lua hash-table rehashing.
 * Avoid GetDescendants() calls during active flight — index structural panels, cores, and weak points directly in flat lookup tables at segment build time.
 * Profile MicroProfiler on mobile specifically during a Downtown Core explosion + segment spawn simultaneously, targeting <12ms frame time on mid-range Android.
 * Cap ViewportFrame camera updates — only spin Garage/Shop 3D previews while that specific modal is .Visible == true; immediately pause their RenderStepped loops when closed!
 * Use RunService:BindToRenderStep with explicit Enum.RenderPriority.Camera.Value + 1 for the chase camera so rocket and camera never jitter out of sync by 1 frame.
 * Eliminate wait() / spawn() legacy globals everywhere in favor of task.wait(), task.spawn(), and task.defer().
 * Run a 20-minute "soak test" (30 consecutive runs without rejoining) monitoring Stats:GetTotalMemoryUsageMb() and Lua heap size to confirm flat, zero-leak memory curves.
## 12. Audio Design, Dynamic Music & Mobile Haptics (276–300)
 * Build a 3-layer adaptive music stem system — Layer 1 (Groove/Bass) plays in Hub & early Suburbia; Layer 2 (Drums/Lead) fades in at 3x+ Chain or Band 2+; Layer 3 (High-Energy Synth) kicks in at 5x Chain or Final 15s of Races.
 * Duck background music volume by -4 dB for 0.3s during massive Core/Propane explosions so big impacts hit with cinematic punch.
 * Add subtle Doppler "whoosh-by" SFX when skimming close past tall Downtown towers or overhead bridges at 120+ m/s.
 * Layer impact audio into 2 tracks — a crisp transient crack (glass/wood/metal) + a low-end sub-bass thump scaled by collision impulse so phone speakers feel punchy without clipping.
 * Randomize pitch (0.92–1.08) on repeated debris/glass hits so smashing 10 panels in a row sounds organic instead of robotic machine-gunning.
 * Add a clean ascending pentatonic chime scale on 1X → 2X → 3X → 4X → 5X CHAIN! hits, peaking with a bright harmonic chord on 5X.
 * Add a subtle downward "power-down" tone when your Chain drops so you hear the reset even if your eyes are glued to an obstacle.
 * Add a distinct hydraulic hiss + turbine wind-down SFX when engaging AIR-BRAKE, and a sharp steam-vent beep if you overheat the 3s capacitor.
 * Add a crisp subtle "click-chime" when the 30s Air-Brake capacitor hits 100% ready again.
 * Add a celebratory brass/synth stinger when bursting through a Personal Best or Friend Distance Gate.
 * Add a distinct "Ignition Roar + Clamps Releasing" sound during the 1-second launch pad takeoff.
 * Add tactile UI micro-sounds — light mechanical click on tab switch, heavier pneumatic bolt-on sound on Garage upgrade, warm coin/rubble cascade on Run Complete count-up, triumphant chord on Tier Unlock.
 * Add a subtle "Low Hull Alarm" double-chirp (once when crossing below 25% Hull—never an annoying infinite loop) so players notice critical hull immediately.
 * Make the ≤15% Fuel engine sputter unmistakably rhythmic (cough... cough... sputter) so it contrasts clearly with the steady thruster roar.
 * Use Roblox SoundGroups (Music, SFX, UI, Ambience) with a master CompressorSoundEffect on SFX so simultaneous chain explosions never distort or clip on mobile speakers.
 * Add spatial RollOffMinDistance / RollOffMaxDistance on Hub pad launches and Hub fireworks so audio feels grounded in 3D space.
 * Add a subtle crowd-cheer / horn fanfare when triggering Server-Wide 2x Rubble Frenzy.
 * Build a clean Haptic Language (HapticService) with distinct motor intensities:
   * Glass shatter: 0.15 for 0.04s
   * Wood / Stone break: 0.45 for 0.08s
   * Core / Propane blast: 0.85 for 0.14s
   * Near-miss graze: 0.20 double-tap
   * Fuel sputter (<15%): 0.30 rhythmic pulse
 * Add a HAPTICS: ON/OFF toggle inside the Settings menu for players who prefer vibration off.
 * Play a crisp, satisfying "magnetic zip" SFX when a Fuel or Shield Cell snaps into your rocket via magnet pull.
 * Play a subtle wind-chime / rising whoosh while riding inside a Thermal Updraft.
 * Play a distinct metallic "clang + ricochet ping" whenever your rocket banks off a Stone or Steel face.
 * Play a dramatic slow-down "crash boom + settling rubble" sound during the 0.6s run-end wreck beat.
 * Mute/duck flight loops immediately on GuiService.MenuOpened (Roblox Esc menu) so thruster noise doesn't blare while a player adjusts Roblox settings.
 * Verify every SoundId in AudioController.lua is owned/licensed and loads cleanly with zero "Failed to load sound" console warnings in live servers.
## 13. Onboarding, First-Time User Experience (FTUE) & Accessibility (301–325)
 * Make the first 5 seconds of a brand-new player's life magical — spawn them facing the sunlit Hub Podium & Canyon Overlook with a big pulsing LAUNCH YOUR FIRST ROCKET! prompt (no walls of text, no popups blocking spawn).
 * Run 1 Teaching Stretch choreography:
   * 0–60m: Wide glass archway directly ahead → instant joyful shatter + +RBL popup.
   * 60–140m: Bright neon Fuel Cell beacon slightly right → teaches steering + pickup magnet.
   * 140–220m: Soft wood frame → teaches Hull cost gently (~10% damage).
   * 220m+: Seamless blend into normal Band 1 Suburbia.
 * Show a 2-second animated translucent thumb-drag ghost icon over the left steer zone on Run 1 ONLY, vanishing the instant the player touches the screen.
 * Guarantee Run 1 earns enough Rubble to buy Upgrade #1 (≥35 RBL) even if the player crashes at 250m.
 * Guide the player to their first upgrade cleanly — after Run 1, pulse the HUB / UPGRADES button, then softly highlight GARAGE → Engine Lv1, releasing all guidance the instant they buy 1 upgrade.
 * Keep all UI text strictly concise (3–6 words max per label) so Ages 9+ players never skip reading instructions.
 * Add a LEFT-HANDED CONTROLS toggle in Settings that swaps the Steer Stick to the right half and THROTTLE / AIR-BRAKE to the left half for left-handed mobile players.
 * Add a COLORBLIND-SAFE palette toggle in Settings — ensures Fuel (lime/orange + gas icon), Shield (cyan + shield icon), and Explosives (red + flame/hazard stripes) are always distinguishable by shape + icon, never color alone.
 * Add a REDUCE SCREEN SHAKE / FLASHES toggle in Settings (scales camera shake to 25% and disables bright impact flashes) for motion-sensitive players.
 * Verify full Desktop PC controls (WASD / Arrow keys steering, Space / LMB Throttle, Shift / RMB Air-Brake, R instant Fly Again, G Garage, Tab Close modal).
 * Verify full Gamepad / Console controls (Left Stick steer, RT Throttle, LT Air-Brake, A Fly Again, B Back, proper GuiService.SelectedObject navigation in Garage/Shop/Hub) — Console players are a huge, high-retention Roblox segment!
 * Support iPad / Tablet layouts cleanly — cap maximum button physical size using UISizeConstraint so THROTTLE, AIR-BRAKE, and the STEER STICK don't bloat into giant dinner plates on tablets.
 * Support ultrawide phones & notched screens (ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets on gameplay HUD, None only on full-bleed blur backdrops) so nothing hides behind camera cutouts or home-bar swipes.
 * Verify minimum 4.5:1 text contrast ratio on all buttons, prices, and HUD counters against bright sky and sunlit road backgrounds.
 * Add crisp visual icons beside every Settings option (Music, SFX, Haptics, Invert Y, Graphics, Left-Handed) for instant scanning. [emoji prefixes in the original]
 * Add a subtle TIP line on the 1-second loading / launch transition (e.g., "Feather Air-Brake to snipe Cores!", "Smash Fuel Tankers to refuel mid-run!", "Ride Updrafts to gain free altitude!").
 * Ensure touching SKIP on Emergency Refuel has a 0.5s anti-accidental-tap guard so frantic thumb-tapping right as you crash doesn't accidentally dismiss or accidentally buy Continue.
 * Make the RUN COMPLETE FLY AGAIN button large, centered-right, and green so muscle memory makes starting Run 2 effortless.
 * Show an unmistakable visual arrow on the SHOP button only when a free Daily Reward is ready — never fake notification dots to bait players into paid Robux menus.
 * Localize number formatting cleanly (1,250, 14.5K, 1.2M) everywhere so high-Condemn scores never overflow text boxes.
 * Add a clean HELP / CONTROLS 1-page visual diagram inside the Settings menu showing Mobile, PC, and Controller bindings at a glance.
 * Ensure brand-new players cannot accidentally trigger Daily Course or 2v2 Race before completing Run 1 (or show a gentle "Complete 1 run to unlock!" tooltip) so their first experience is always the tuned teaching stretch.
 * Keep text sizes readable on small 5.5" phones (minimum 14px equivalent for body, 18px+ for primary HUD values).
 * Ensure zero English slang or confusing jargon — e.g., label CONDEMN clearly as PRESTIGE (CONDEMN) • +25% RBL so new Roblox players immediately recognize what it is.
 * Verify all user-facing strings pass Roblox's Localization Table readiness (AutoLocalize = true on static UI labels, false on dynamic numbers/usernames) so Roblox's auto-translator can unlock international audiences.
## 14. Security, Anti-Exploit, Analytics & Release Engineering (326–350)
 * Enforce server-side Air-Brake capacitor state in RunCore.lua — track airBrakeCharge (0–3.0s), rechargeRate (0.1/s), and overheatUntil authoritatively on the server so exploiters can't spoof infinite slow-motion flight.
 * Enforce server-side minimum speed floor (≥55 m/s) so exploiters can't pause velocity at 0 m/s to farm regen or spoof endless survival.
 * Validate every pickup claim against server-known (rocketPos, magnetRadius + tolerance) and reject claims for pickups >40 studs away or behind the despawn plane.
 * Validate every structure/core break claim against the server's deterministic segment table — reject duplicate panel IDs, out-of-range segment IDs, and impossible hit rates (>25 panels/sec).
 * Validate Destruction Chain timestamps strictly on the server (os.clock() - lastHitTime <= 2.8s) so clients can't freeze their chain at 5X permanently.
 * Clamp all incoming client steering/throttle vectors (math.clamp, NaN/Inf rejection via x ~= x check) before passing into RunCore.
 * Rate-limit all economy & social remotes per-player with token buckets (while routing BUY MAX as a single atomic remote so legit fast clicking never hits rate limits!).
 * Sanitize and validate all ProfileStore loads — clamp negative Rubble, NaN stats, or out-of-bounds track levels gracefully without wiping valid saves.
 * Add a clean DataStore version prefix (v1_live_) when flipping Public so every dev/SelfTest profile from the Private phase is 100% isolated from live launch leaderboards.
 * Implement graceful BindToClose shutdown that flushes all active player profiles and pending OrderedDataStore writes within Roblox's 30-second shutdown window.
 * Wrap all OrderedDataStore, BadgeService, SocialService, and MarketplaceService calls in pcall with exponential backoff so Roblox API hiccups never break a player's run or hub UI.
 * Verify TextService:FilterStringAsync on any custom Loadout/Party strings (or restrict Loadout names to safe preset icons/tags to eliminate filter latency entirely).
 * Add a live ServerHealth telemetry heartbeat logging active player count, average server Heartbeat frame time, and active awake-part count to detect server bottlenecks early.
 * Track a complete First-Run Funnel in AnalyticsService (Joined → StartedRun1 → HitFirstGlass → FinishedRun1 → OpenedGarage → BoughtUpgrade1 → StartedRun2) to spot exact D0 leaks on Day 1.
 * Track Air-Brake & Fuel telemetry (avgAirBrakeUsagePerRun, overheatCount, runEndReason distribution: target ~45% Fuel, ~40% Hull, ~15% Ground) so you can tune balance with real data.
 * Track Race adoption telemetry (raceQueueStarts, raceCompletions, botBackfillRate, rematchRate) to measure multiplayer stickiness.
 * Track Monetization funnel per item (2xThisRun, EmergencyRefuel, StarterPack, ServerFrenzy, 2xPass, Cosmetics) so Stage 6 tuning doubles down on top earners.
 * Add a clean in-game VERSION badge (v2.4) in the bottom corner of Settings so whenever you or a player records a bug clip, you instantly know which place version they were on. [Note: this pass ships as v2.5 — badge should read the current version.]
 * Automate a pre-publish checklist script in CI verifying: zero print() debug spam in hot loops, stylua --check clean, selene 0 warnings, luau-lsp 0 errors, all Lune + Monte Carlo specs green, and Open Cloud SelfTest failed = 0.
 * Upload both final 16:9 Thumbnails + the 1:1 Icon to Creator Hub and enable Roblox's Thumbnail Personalization / A/B Testing so Roblox automatically serves the higher-CTR cover to new players.
 * Add a short 15–20 second gameplay video trailer (once this final pass ships!) showing the open-air canyon, 5x Chain Downtown collapse, 3D Hub Podium, and 2v2 Race finish—video previews boost Roblox store conversion significantly.
 * Populate the Roblox Experience Description with scannable emoji bullets + Launch Codes (LAUNCH, ROCKET, DEMOLISH) and a "Join Railside Studio for +10% Rubble!" callout.
 * Verify Content Maturity Questionnaire (Ages 9+ / Mild) and Device Compatibility (Phone, Tablet, Desktop, Console) are all checked and active in Creator Hub.
 * Run a live 4-player stress test in a private server (you + 3 alt/friend accounts) flying a 2v2 Race simultaneously to verify shared first-hit destruction, per-player fuel cells, Podium display, and zero network lag before flipping Public.
 * Set up a Day-1 / Day-3 / Day-7 Creator Analytics review rhythm checking your §10 targets (Median Session 10–13m, D1 ≥10%, ≥50% Run 1 → Run 2 conversion) and ship your pre-staged Week 2 named update right on schedule to keep the Roblox algorithm fed.
