# Demolition Day — Fix Pass 4 (v2.4) — Ember build task

**Builder:** Muse Ember 1.1 via the Pydantic harness (OpenRouter, paid lane `meta/muse-ember`).
**Supervisor:** Jeff (commits, PR, CI, publish, SelfTest — the builder never does these).
**Branch:** `demolition-day-v24`. **Base:** main `82cb10f` (place v11, v2.3).
**Source:** Michael's 325-item frame-by-frame audit of his v11 playtest recording, pasted 2026-12-09, reproduced VERBATIM below (numbered continuously 1–325 across his 11 sections). His Top 7 "Must-Fix Before Publish" Blockers are the gating priority order.

## Coverage discipline (non-negotiable)

- Every numbered row closes in `COVERAGE_FIXPASS4.md` as exactly one of:
  (a) implemented + verified with fresh evidence (name the evidence: test, SelfTest assertion, grep, CI job),
  (b) implemented with a stated deviation Michael must rule on,
  (c) blocked with evidence.
- No silent drops, no summary glosses. Work section by section; after each section, update the coverage rows for that section in COVERAGE_FIXPASS4.md.
- Pre-flagged (b) rows (supervisor ruling, do not fight these): row 13 (Creator Hub product creation is Michael's manual step — wire GetProductInfo + clean "Coming Soon" states, never invent live IDs); rows 317–320 (Creator Hub clicks — implement everything code-side, mark (b)); rows 322–323 (device stress test + fresh-account playtest — build the budgets/assertions, verdict is a real device); row 306/311 (implement the dev-data wipe mechanism + segregation check; the wipe itself executes at the Public flip, not now); row 2/285 (PNG art — implement with the game's vector/icon-font system + "RBL" abbreviation; custom PNG art is a (b) deviation).
- Keep all monetization `productId = 0` placeholders unless a real ID exists in config. Never invent product IDs.
- Gates that must stay green after every section: StyLua format, Selene lint, luau-lsp strict, Lune unit tests (incl. the Monte Carlo anti-infinite gate), Rojo build + structure assertions. New SelfTest assertions in §11 (rows 307–316) are part of the work, not an afterthought.
- Top 7 blockers gate the ship: (1) currency distinction rows 1–3; (2) economy rows 26–33; (3) races rows 56–68; (4) Emergency Refuel + mode clarity rows 4–10; (5) UI overlaps rows 91–101 + contract tracking row 35; (6) hub/rocket polish rows 126–135, 161–163, 216–218; (7) landscape + beacons rows 246–250, 276–283.

## The 325 items (verbatim)

### Section 1 — Currency Identity & Monetization Clarity (rows 1–25)

1. Eliminate the R abbreviation for Rubble immediately — 37,809 R, +7,339 R, and 1,025 R look nearly identical to Robux (49 R$, 129 R$), confusing players and risking Roblox UI guideline flags.
2. Design a distinct Rubble currency icon — use a stylized orange-and-gold cracked brick / rubble gem PNG next to all Rubble numbers instead of a generic coin or R suffix (e.g., [BrickIcon] 37,809 or 37,809 RBL).
3. Use Roblox's official Robux hex-coin symbol for all paid items — format paid buttons as the Robux symbol + 49, 129, 249 with a dedicated purple/teal Robux button theme never used for Rubble.
4. Fix the missing 1x EMERGENCY REFUEL / CONTINUE prompt on Hull 0% — at 0:36, 0:46, and 1:08, Hull hits 0% and skips straight to RUN COMPLETE with zero option to continue.
5. Fix the FLY AGAIN Daily Course trap — walking through the Course of the Day archway (0:24) and tapping FLY AGAIN (0:42) silently kept you locked in Daily Course mode (where Emergency Refuel is disabled), with no HUD indicator saying you were still in Daily Course.
6. Add a clear mode pill (DAILY COURSE • LOANER vs. NORMAL RUN) on the flight HUD and Run Complete screen, plus a SWITCH TO NORMAL RUN option on Daily Course end screens.
7. Trigger 1x EMERGENCY REFUEL (25 Robux) on BOTH Fuel 0% and Hull 0% during every normal run, giving a clear 4-second countdown (REPAIR 50% HULL + 50% FUEL — 25 Robux) with a crisp SKIP button.
8. Show exact value on the Emergency Refuel popup — display "Keep your 5x Chain & push past 1,500m!" so players understand why paying 25 Robux right now is worth it.
9. Fix 2x THIS RUN (25 Robux) inconsistency — it failed to appear on your 7,339 Rubble run (0:38), then appeared on 1:10 (2x (+19,489 R) • 25 R$) where the displayed bonus didn't match the TOTAL RUBBLE line (+16,748 R vs. +19,489 R during count-up).
10. Lock 2x THIS RUN math to the final post-multiplier run total and only show the button once the odometer count-up finishes so the numbers always match.
11. Make STARTER 59 R$ (bottom-left Hub, 0:00–0:24) visually pop — give it a gold shimmer border and a 3D preview modal showing the exact Hazard Stripe skin, Flame trail, 30m 2x Rubble boost, and Rubble bundle included.
12. Hide STARTER 59 R$ permanently once purchased (and only surface it after Run 2–3 for brand-new accounts so it doesn't clutter first spawn).
13. Wire every single Robux product and Game Pass ID in Creator Hub before publishing so zero buttons throw "Product ID pending Stage 5 setup" errors.
14. Build a dedicated GAME PASSES tab in the Shop (0:04) featuring 2x RUBBLE PASS (Launch Week 149 / Reg 249), VIP PASS (149), and EXTRA LOADOUT SLOTS (119) with clear benefit bullets.
15. Build a dedicated RUBBLE PACKS tab in the Shop (0:04) with progression-scaled bundles (10x Avg Run, 30x Avg Run, 100x Avg Run) showing a "MOST POPULAR" and "BEST VALUE" tag.
16. Add a LAUNCH WEEK 40% OFF strikethrough badge on the 2x Rubble Pass (~~249~~ 149).
17. Make 2x SERVER FRENZY (15 MIN • 129) clearly show what it does — add a tooltip/confirmation modal ("Gives ALL 10 players 2x Rubble for 15 minutes + Hub Fireworks!").
18. Allow stacking or extending 2x SERVER FRENZY when already active (at 1:32 it turns green 2x FRENZY ACTIVE! 10m left—let another player add +15m for 129 if they want to keep the party going).
19. Clarify +4 (119 R$) in the Rocket Garage (1:14–1:30) — rename to +4 LOADOUTS • 119 so players instantly know what they are buying.
20. Add a GIFT option on Game Passes / Server Frenzy — gifting passes to friends in the hub is a huge Roblox revenue driver.
21. Add an unobtrusive "Need more Rubble?" prompt if a player taps an unaffordable upgrade in the Garage, linking directly to the scaled Rubble Packs tab.
22. Never use purple for non-Robux buttons — keep purple strictly reserved for Robux purchases (BUY MAX is correctly blue/cyan now; keep it that way).
23. Show real-time Robux prices pulled via MarketplaceService:GetProductInfo() so any price tuning in Creator Hub automatically reflects in-game without code edits.
24. Add a clean receipt-processing spinner (Processing...) during Robux prompts so players don't double-tap buttons.
25. Fire a celebratory purchase VFX + chime (confetti/gold burst) when any Game Pass, Skin, or Rubble Pack completes.

### Section 2 — Economy Rebalance & Progression Depth (rows 26–55)

26. Fix the "maxed out in 2 runs" economy collapse immediately — earning 7,339 → 5,603 → 19,489 Rubble in 3 short runs while BUY +10 costs only 5,448–7,966 Rubble lets players max the entire game in 5 minutes.
27. Cut base early-run Rubble payouts by ~80–85% — a starter run should pay 40–120 RBL, a mid-tier run 300–900 RBL, and a deep Tier 4 run 2,000–5,000 RBL.
28. Implement exponential upgrade cost curves per track — Lv1 = 35 RBL, Lv5 = 450 RBL, Lv10 = 4,500 RBL, Lv15 = 25,000 RBL, Lv20 = 120,000 RBL so maxing a single track takes multiple sessions and maxing all four requires smart Condemn prestiging.
29. Fix the broken WARHEAD 30/50 and GUIDANCE 20/40 tab counters (1:26–1:30, 2:22, 2:40) — both tabs show unmaxed totals (30/50, 20/40) even though every visible upgrade card is MAXED. Expose the missing upgrade lines or fix the denominator math.
30. Increase upgrade depth per line from 10 levels to 15–20 levels (or add Tier II / Mk.II prestige sub-tracks) so progression feels genuinely deep.
31. Fix the broken ALL TIERS UNLOCKED: THERMAL SURGE (12 / 12 ★) banner (1:14–1:30) — it displays 12/12 ★ even when ENGINE is only 17/40, removing all mid-track milestone anticipation.
32. Space Qualitative Tier Behaviors across the full track (e.g., unlock at Track Levels 8, 18, 30, 40) instead of dumping all of them in the first 12 levels.
33. Fix the 4x Contract payout discrepancy — at 0:30 toast says (+420 R) but Run Complete at 0:40 says (+1,680 R); at 0:46 (+490 R) vs. (+1,960 R); at 1:02 (+525 R) vs. (+2,100 R); at 2:16 (+385 R) vs. (+1,540 R). Audit multiplier stacking so the toast and ledger match 100%.
34. Scale Contract rewards cleanly with progression — early contracts 50–150 RBL, mid 300–800 RBL, high Condemn 1,500–4,000 RBL, never inflating past full run payouts.
35. Fix Destroy 2 Fuel Tankers: 0/2 and Detonate 2 Propane Depots: 0/2 never incrementing (0:40, 0:48, 1:10, 2:18, 2:38) — verify tanker and propane destruction events actually fire the Contract progress hook.
36. Re-balance Hull damage vs. sustain — at 0:28 Hull drops from 100% to 27% in 2 seconds (too spiky early), while at 1:46–2:16 (Loaner build) Hull stays at 99–100% for 1,500m (too invincible). Smooth out material impact curves.
37. Re-balance Fuel burn on Loaner / Maxed builds — at 0:36 you went 934m using only 8% fuel (92% left); at 2:16 you went 1,498m with 59% fuel left. Tighten base cruise burn and deep-band fuel scarcity so runs naturally terminate around 60–120s.
38. Fix 2x SERVER FRENZY double-applying or inflating Contract/Run totals — ensure Frenzy strictly multiplies base run Rubble by 2.0x once.
39. Create genuine build trade-offs (Build Budget / Weight System) — if players can max all 4 tracks simultaneously with zero trade-off, the 4 builds (Endurance, Ram, Ricochet, Speed) merge into one omni-rocket. Add either mutually exclusive Core Modules (pick 1 of 4 active specializations per Loadout) or steep cross-track cost scaling.
40. Add 4 selectable Rocket Specializations (1 active per Loadout) — e.g., Juggernaut Core (Ram), Pinball Core (Ricochet), Marathon Core (Endurance), Afterburner Core (Speed) so Loadout Slots actually matter.
41. Verify CONDEMN threshold requires real progression — lock Condemn until lifetime damage/distance equals ~45–60 minutes of play, and make each Condemn level unlock a new Rocket Aura + higher track caps (+5 levels per Condemn).
42. Fix NEXT MILESTONE: 7,490m / 10,000m • Apex Legend (0:42, 0:48, 1:10, 2:18, 2:38) — wipe dev-test PB data and ensure milestone progression feels reachable (500m → 1,000m → 2,000m → 3,500m → 5,000m → 10,000m).
43. Award tangible milestone rewards (free Rubble bursts, exclusive Skins, Trails, and Roblox Badges) when crossing each distance milestone.
44. Add a DAILY COURSE participation threshold reward (e.g., "Beat 1,000m today for +500 RBL!") clearly tracked on the Daily Course end screen.
45. Prevent Run Complete from showing + UPGRADE READY! when every upgrade is maxed (2:18, 2:38) — check actual purchasable upgrades before lighting up the red badge.
46. Check GARAGE red notification badge count (1) — at 1:32–2:28 it still shows a red 1 badge even after you maxed all upgrades!
47. Add a Rubble sink for maxed-out endgame players — e.g., Rubble Cosmetic Crates / Master Skins (high Rubble cost, non-P2W) or Overclock Boosts so endgame players never sit on useless Rubble.
48. Balance Core payouts by distance band — Band 1 Cores = modest reward, Band 2 = 2x, Band 3 = 4x, Band 4+ = 8x so deep survival is always more lucrative than early-stretch farming.
49. Balance Destruction Chain scaling — cap at 5x (or 8x with Ricochet Core) and enforce a strict 2.5s visible drain timer so maintaining 5x is a genuine skill check.
50. Add a small Distance Bonus line that scales visibly — at 0:38, 934m (+11 R) feels pointlessly tiny next to +7,298 R; either make distance ~10–15% of total payout or fold it cleanly into the score formula.
51. Ensure Damage Dealt and Rubble Earned have a clean, intuitive ratio (e.g., 100 Damage = 1 RBL) so players can mentally estimate payouts mid-flight.
52. Add a PLAY WITH FRIENDS (+15% RBL) live multiplier displayed in the Multipliers (CONDEMN / Social) row on Run Complete.
53. Add a FIRST WIN OF THE DAY bonus (+2x on your first Race win or Daily Course run each day) to boost D1/D7 retention.
54. Re-run the Lune Monte Carlo anti-infinite simulation on the new nerfed/rebalanced numbers and attach the pass report before publishing.
55. Wipe all inflated dev-test DataStore profiles (65,170 R, 7,490m PB, 176,915 Score) prior to flipping the experience Public.

### Section 3 — Shared-Course Multiplayer Races Overhaul (rows 56–90)

56. Fix the fatal "empty race" bug — when launching START FREE-FOR-ALL / START 2v2 / SOLO BOT PRACTICE (1:40, 2:26), zero rival players or AI bot rockets ever spawn or appear in the standings (1st: 0, 1st: 12,273 only).
57. Fix the fatal "track ends in empty sky void" bug in Races — at 2:16 (1,498m), the entire canyon stops generating and the rocket flies out into blank blue sky before abruptly triggering RACE COMPLETE.
58. Fix the broken RACE COMPLETE — PODIUM RESULTS! screen (2:18, 2:38) — it currently displays ZERO podium, ZERO 1st/2nd/3rd placements, ZERO rival/team scores, and ZERO placement bonus; it's just a relabeled solo Run Complete card.
59. Build a real Race Podium & Results table showing: FFA: 1st / 2nd / 3rd / 4th ranks, player avatars/names, Damage Claimed, Cores Stolen, and Placement Rubble Bonus (+500 / +250 / +100 RBL). 2v2: RED TEAM WINS! vs. BLUE TEAM banner, combined team scores, and individual contribution breakdown for all 4 racers.
60. Fix the 1-frame stale HUD flash when launching a Race (1:44) — for a split second at race start, it flashes the previous solo run's FUEL 84%, HULL 0%, 92,248, 1,546m, and 5X CHAIN! underneath IGNITION!. Reset client HUD state before fading in.
61. Implement working AI Bot Racers for SOLO / BOT PRACTICE RACE and lobby backfill — spawn 3 distinct AI rockets (Bot_Apex, Bot_Viper, Bot_Blaze) that actually fly down the shared course, steer toward cores, shatter structures in real time, and post live scores to the standings pill.
62. Show all racers' live scores in the top-right Standings Pill — expand 1st: 5,448 into a compact 3–4 row live leaderboard (1st: You 5,448 | 2nd: @Alex 4,910 | 3rd: Bot_Viper 4,120) or RED: 8,210 | BLUE: 7,890 in 2v2.
63. Render visible rival rockets + team-colored wingtip trails in the canyon (Red vs. Blue in 2v2; distinct bright colors in FFA) with crisp floating nameplates (#2 • @Alex • +120m).
64. Implement real First-Hit Shared Destruction feedback — when a rival smashes a building or core ahead of you, play a client-side shatter + show a subtle floating "CLAIMED BY @Alex!" tag and immediately open the hitbox so you fly cleanly through the debris hole.
65. Verify Per-Player Instanced Fuel & Shield Pickups in Races — ensure when Rival A grabs a Fuel Cell, it disappears only for Rival A while remaining bright and collectible for you.
66. Implement the 8-second Per-Player Refill Orb on destroyed Fuel Tankers / Shield Depots so trailing racers can still refuel off a tanker the leader already smashed.
67. Add a clean RACE FINISH LINE or TIME / ALL-OUT end condition — clearly tell racers at the start whether the race is a 2,000m Sprint (with a massive checkered Finish Arch!) or Last Rocket Flying / 90-Second Score Blitz, instead of abruptly ending mid-air at 1,498m or 635m.
68. Add a crisp 3-2-1 synchronized countdown on a multi-lane starting grid so all 2–6 rockets blast off together side-by-side at GO!.
69. Add a live Party Lobby UI inside SHARED-COURSE MULTIPLAYER RACES (1:40, 2:26) — show current party members, an INVITE SERVER PLAYERS list, a READY toggle, and a JOIN EXISTING QUEUE button.
70. Wire the physical 3D RACE PAD in the Hub (0:00, 0:14, 0:24) — stepping onto the pad should visibly light it up, display 1/4 PLAYERS READY (STARTING IN 15s...), and send a clean non-blocking invite toast to the rest of the hub ("@sportfolio is queuing for a Race! [JOIN]").
71. Fix the clipped text on the Hub RACE PAD sign (0 / 4 PLAYERS RE cut off at 0:14, 0:24).
72. Add an AUTO-BACKFILL WITH BOTS toggle on Race queues so if only 2 real players queue for 2v2 or FFA, the match still launches cleanly after 15 seconds instead of waiting forever.
73. Make BUILD MODE: EQUALIZED LOANERS vs. OPEN BUILDS visually obvious with a colored toggle pill and 1-line explanation ("Everyone flies the same maxed rocket" vs. "Bring your own Garage upgrades").
74. Add a SPECTATE REMAINING RACERS state if you crash out early in a 2v2 or FFA race while others are still flying, with a LEAVE TO HUB option if you don't want to wait.
75. Show a live GAP TO LEADER indicator (-420 pts behind 1st or +310 pts ahead) right under the Race Standings Pill.
76. Add a CORES STOLEN / FIRST HITS stat on the Race Podium screen to celebrate aggressive front-running.
77. Add a SCAVENGER / SURVIVOR callout badge on the Race Podium for whoever flew the furthest or conserved fuel best.
78. Award RACE WINS leaderboard tracking in the Hub Plaza alongside Best Distance and Best Score.
79. Add a 1-tap REMATCH (SAME LOBBY) flow that actually queues all consenting racers from the previous match into a fresh seed together.
80. Add a TEAM CHAT / QUICK EMOTE ping on the Race Podium (GG!, REMATCH!, NICE SHOT!) for mobile players.
81. Ensure 2v2 assigns clear Red/Blue HUD accents (e.g., a subtle Red or Blue team badge next to your Score pill) so you immediately know which team you're on.
82. Disable Emergency Refuel and 2x This Run cleanly in Races without showing broken disabled boxes, and display a small "Fair Play: Equalized" tag on the podium.
83. Add a RACE STREAK bonus (+10% Rubble per consecutive race played in the same lobby) to keep parties racing together.
84. Prevent ABORT RUN -> HUB in Settings from leaving ghost racers stuck in a live match — cleanly forfeit the player and award remaining racers their standings.
85. Add a MINIMAP / PROGRESS BAR strip at the top during Sprint Races showing tiny colored rocket pins for all racers' distances along the 2,000m track.
86. Broadcast a slim Hub Toast when someone wins a multiplayer race ("@sportfolio won a 4-Player FFA Race!").
87. Add a DAILY RACE CONTRACT (e.g., "Finish 1 FFA or 2v2 Race") to funnel solo players into trying multiplayer.
88. Ensure non-colliding rival rockets turn slightly translucent when within 10 studs of your nose so they never block your view of a core.
89. Play a distinct trumpet/checkered-flag fanfare on 1st Place finish and a punchy upbeat chord on 2nd/3rd.
90. Write a dedicated Stage 2 SelfTest for Race end-to-end asserting: 2+ racers spawn, track generates past 3,000m without ending in void, first-hit claims damage once, fuel cells refill both racers, and Podium Results payload contains ranked entries.

### Section 4 — Critical UI Bugs, Overlaps & Layout Fixes (rows 91–125)

91. Fix +3% FUEL / +6% FUEL / +9% FUEL text smearing over the bottom of the FUEL bar (0:26–2:30) — spawn pickup delta popups cleanly below the bar with a quick float-up-and-fade tween, never permanently stuck on the frame border.
92. Fix +100% HULL / +10% HULL text smearing over the bottom of the HULL bar (1:46–1:52) with the exact same clean float-and-fade fix.
93. Fix the COSMETIC SHOP header colliding with the red CLOSE button (0:04–0:08) — ROTATES IN 12:13:59 clips directly behind CLOSE; shorten to COSMETIC SHOP on the left and put ROTATES: 12:13:59 in a pill next to it with UIListLayout spacing.
94. Fix TRAILS & FX colliding with PASSES in the Cosmetic Shop tab bar (0:04–0:06) — reads as TRAILS & FXPASSES; use a UIGridLayout or UIListLayout with Padding and TextScaled + UITextSizeConstraint.
95. Fix the Settings dropdown menu opening directly over THROTTLE and AIR-BRAKE while flight continues unpaused (2:30–2:32) — either dock the Settings popup centered with a dimmed backdrop (and pause solo runs / warn in multiplayer) or shrink it into a compact top-right strip above THROTTLE.
96. Fix RUN COMPLETE auto-scrolling past the top stats (0:48, 1:10, 2:18, 2:38) — Distance Flown, Damage Dealt, and Cores Smashed are scrolled out of view by default! Remove unnecessary scrolling by tightening vertical padding so ALL key stats + Total Rubble + 2 Contracts fit cleanly on one screen without scrolling.
97. Fix CONTRACT COMPLETE green toast overlapping ENTERING MAIN STREET - BAND 1 (0:30) — queue top-center banners in a single non-overlapping notification lane so one fades before the next appears.
98. Fix CONTRACT COMPLETE green toast overlapping the Score / 2x FRENZY pill (0:46, 1:02, 2:16) — cap toast max width (~42% of screen) and anchor strictly dead-center below the Fuel/Hull/Score row.
99. Fix SONIC BOOST! overlapping 1000m MILESTONE! dead-center on screen (2:10) — stack or prioritize milestone banners above speed callouts.
100. Fix CRUNCH! getting buried behind flying wooden panels (0:36) and ensure all Shatter FX comic popups render in ScreenGui (or high-priority AlwaysOnTop layer) cleanly offset from dead-center.
101. Fix the Hub SERVER DESTRUCTION: 0 / 50,000 top bar colliding with the 3D CO-OP SERVER DEMOLITION METER sign directly behind it (0:00, 0:12, 0:14, 1:38, 2:24) — keep the meter in ONE place (either the sleek top HUD bar OR the 3D Jumbotron, not both stacked on top of each other).
102. Anchor the Hub Rubble balance pill (37,809 R) cleanly to the top-right or top-left safe area instead of floating awkwardly in upper-mid-left next to the Server Destruction bar (0:00–0:24, 1:32–1:38).
103. Shrink the 6 left-side Hub menu buttons (GARAGE, SHOP, CONTRACTS, RACES, SPECTATE, STARTER at 0:00–0:24) — currently they span the entire vertical height of the screen; switch to sleek compact square icon tiles (56×56px) with crisp tiny labels underneath.
104. Ensure zero overlap between LAUNCH!, DAILY COURSE, CONDEMN!, 2x FRENZY, and the mobile Jump button — keep the Hub bottom-right cluster cleanly spaced and disable the Jump button whenever a modal is open.
105. Fix 1.LOADOUT 1 / 2.LOADOUT 2 spacing in the Garage (1:14–1:30) — format cleanly as ✓ BUILD 1 and BUILD 2.
106. Fix Drag to spin overlapping the bottom of the 3D rocket inside the Garage ViewportFrame (1:14–1:30, 2:22, 2:40) — anchor a tiny subtle ↻ Drag hint in the bottom-right corner of the frame.
107. Fix the top-left IGNITION! text clipping behind the wooden archway (0:26, 0:44) — IGNITION! should render cleanly in ScreenGui with a bold outline and fade out in 0.8s.
108. Fix +1 R (3x) / +47 R (3x) floating damage popups overlapping the rocket or left edge (0:54, 1:48, 2:08) — use crisp UIStroke outlines, slightly larger font for core hits, and smooth upward-arc tweening.
109. Add a subtle backdrop dim behind Settings dropdown (2:30) so buttons read crisply over bright streets.
110. Add a BACK / ESC keybind and Android hardware back-button support to close any open modal cleanly.
111. Standardize button corner radii (UICorner) and border stroke widths (UIStroke) across Hub, Garage, Shop, Races, and Run Complete for cohesive visual polish.
112. Add crisp pressed-state feedback (0.94 scale tween + click SFX) to every single Hub, Garage, Shop, and Flight button.
113. Fix THROTTLE orange fill bar (0:26–2:36) — make the mini gauge inside the THROTTLE button dynamically animate from 0% to 100% as you hold throttle (currently it looks static).
114. Add a visual active state to AIR-BRAKE — glow cyan and animate air-flap arrows when held.
115. Make the left STEER STICK semi-transparent when untouched and dynamically recenter wherever the left thumb touches the left half of the screen.
116. Add a clean SFX: ON/OFF toggle separate from MUSIC: ON/OFF in the Settings menu (2:30).
117. Add a SENSITIVITY slider (Low / Med / High) in Settings for mobile thumbstick steering preference.
118. Add a MINIMAL HUD preview/clarity — verify MINIMAL HUD: ON (2:30) cleanly hides secondary toasts while keeping Fuel, Hull, and Score readable.
119. Fix 2x FRENZY mini-pill under Score during flight (0:44–2:36) — align its left edge cleanly with the Score capsule and add a subtle live timer (2x • 9m).
120. Fix the dark empty gap on the right of the 3X CHAIN! / 5X CHAIN! badge — tighten its width to fit the text and make the bottom yellow timer bar visibly shrink from right to left in real time!
121. Add a subtle pulsing red screen vignette when Fuel ≤ 20% OR Hull ≤ 25% so players feel low-meter danger peripherally.
122. Restore clamped off-screen FUEL CELL directional arrows when Fuel ≤ 35%, pointing cleanly along the left/right mid-screen safe zone.
123. Add a live Rival Distance Pin (▲ @Alex — 240m) on the right HUD edge during solo runs to make beating hub leaders feel tangible.
124. Hide all floating world BillboardGuis (#1 GHOST, CORE) whenever RUN COMPLETE or SETTINGS is open.
125. Test every screen on 4 mobile aspect ratios (iPhone SE 16:9, iPhone 15 19.5:9, Samsung S24 20:9, iPad 4:3) via Studio Device Emulator before publishing.

### Section 5 — 3D Social Hub, Podium & Signage Polish (rows 126–160)

126. Fix the empty #1 CHAMPION sportfolio 7489m Podium (0:12–0:20, 1:38, 2:24) — load and pose the #1 player's actual HumanoidDescription 3D avatar standing triumphantly on the top step with a golden spotlight!
127. Populate #2 RUNNER-UP and #3 RUNNER-UP podium spots with real leaderboard players (or clean stylized holographic trophies when a fresh server has <3 records).
128. Replace the blinding neon-yellow SERVER KING box covering the player's head (0:14, 0:20) — model a properly sized, slightly hovering 3D gold crown positioned 1.2 studs above the avatar's head with a sleek SERVER KING text tag above it.
129. Brighten and texture the 3D Hub floor (0:00–0:24, 1:32–1:38, 2:24) — replace the dark matte gray void with a sunlit concrete airfield tarmac featuring painted yellow safety lines, numbered pad stencils, tire skid marks, and subtle grass/concrete perimeter curbs.
130. Eliminate all overlapping 3D Hub signs (0:00, 0:12–0:24, 1:38, 2:24) — space out the Leaderboard Board, Jumbotron, Course of the Day Archway, and Race Pad so they never visually stack behind each other from spawn.
131. Fix clipped text on every 3D Hub SurfaceGui — BEST SCORE #1 sportfolio 176915 (0:14, 0:20), COURSE OF THE DAY (0:16, 0:22), DEMOLITION JUMBOTRON (0:14, 1:38), and RACE PAD (0:14, 0:24) all clip text at their edges. Enable UIPadding + TextScaled with proper aspect bounds.
132. Fix the 2 empty Cosmetic Pedestals in the Hub (0:02, 0:10, 1:36, 2:24) — Pedestals #3 (249 R$) and #4 (49 R$) have nothing on them! Mount real rotating 3D models on ALL 4 pedestals (Solid Gold Rocket on #3, Neon/Flame Trail Emitter or Shatter FX trophy on #4).
133. Upgrade the Cosmetic Pedestal visuals — replace the plain glowing boxes with sleek waist-high dark-metal display columns topped with translucent glass domes, upward spotlights, and crisp front-facing SurfaceGui name + Robux plaques.
134. Fix overlapping ProximityPrompts on the 4 Cosmetic Pedestals (0:10) — increase spacing between pedestals from ~4 studs to ~9 studs and set MaxActivationDistance = 7 so only the pedestal you are actually facing shows its prompt.
135. Fix the tiny unreadable ROTATES IN 12:13:55 sign behind the pedestals (0:02, 0:10, 1:36) — mount a bold overhead banner reading DAILY FEATURED SHOP • ROTATES IN 12:13:55.
136. Render actual 3D player rockets standing upright on Launch Pads 1–10 — right now the hub has zero visible rockets on launch pads! Seeing 5–10 differently evolved rockets gleaming in the hub is a massive social hook.
137. Add clear numbered blast-pad decals and yellow gantry frames around Launch Pads 1–10 so the hub immediately screams "Rocket Launch Base."
138. Upgrade the COURSE OF THE DAY Archway (0:22–0:24, 1:32–1:34) — replace the plain glowing yellow rectangular bars with a stylized steel truss archway, glowing blue/gold holo-curtain, and a crisp overhead sign displaying COURSE OF THE DAY • TODAY'S #1: 1,546m.
139. Keep ProximityPrompt (Fly Daily Course) from firing accidentally if you just walk past the archway (1:32–1:34) — require stepping directly onto the archway trigger pad or tapping the prompt cleanly.
140. Upgrade the DEMOLITION JUMBOTRON (0:12, 0:14, 1:38, 2:24) — build a tall dual-leg steel truss frame with an LED bezel; when no one is airborne, cycle clean full-screen slides (TODAY'S TOP RUN, SERVER RECORDS, TIP: RIDE UPDRAFTS TO SAVE FUEL!) instead of truncated overflowing text.
141. Remove the redundant floating CO-OP SERVER DEMOLITION METER billboard behind the top HUD bar (0:00, 0:14, 1:38) — mount it cleanly on the Jumbotron frame or keep it exclusively in the top HUD.
142. Add celebratory 3D Hub Fireworks + Golden Confetti whenever 2x SERVER FRENZY activates (1:32–1:38, 2:24).
143. Build a dedicated 3D GARAGE HANGAR structure in the hub (with a glowing GARAGE neon sign and an open bay showing your rocket) so walking into it opens the Rocket Garage naturally.
144. Add a scenic CANYON OVERLOOK viewing deck along the north edge of the hub with glass railings where players can look down into the actual canyon and watch live rockets blast past.
145. Add ambient non-colliding Hub props — parked orange fuel tankers, toolboxes, caution cones, spotlights, radar dishes, pine trees outside the perimeter fence, and a bright daytime cloud skybox.
146. Add glowing painted floor guide-lines leading from Spawn to the Launch Pads, Garage Hangar, Leaderboard Plaza, Daily Archway, and Race Pad.
147. Add a 3D DAILY REWARD Chest / Crate near spawn with a pulsing exclamation mark when the player's daily streak reward is ready to claim.
148. Add a 3D CODES Terminal / Kiosk near the shop pedestals for players who look for code redemption in the world.
149. Show a sleek LIVE red dot + player count on the SPECTATE button when at least 1 other player in the server is currently mid-flight.
150. Add a clear STOP SPECTATING / ◀ PREV / NEXT ▶ HUD bar during Hub Spectating showing the watched player's name, distance, and chain.
151. Give the CONDEMN! Hub button a distinct prestige purple-gold look with a tiny lock or % progress fill until the player reaches the unlock threshold.
152. Add an animated 3D Rocket Takeoff background event in the hub whenever any player hits LAUNCH! (show their pad rocket blast upward with smoke before their instanced run starts).
153. Add subtle hub ambient SFX — light outdoor wind, distant hydraulic hums, and an upbeat energetic garage music loop.
154. Prevent players from falling off the edge of the Hub platform — add clean waist-high guardrails and perimeter fencing around the entire launch complex.
155. Position the Hub spawn camera facing the Podium + Canyon Overlook (with Launch Pads visible to the side) so the first frame a new player ever sees looks like a polished Roblox front-page game.
156. Add a floating YOU arrow or pad highlight pointing to your assigned Launch Pad in the hub.
157. Show each player's CONDEMN LV badge and SERVER KING status cleanly above their head in the hub without bulky neon blocks.
158. Make the RACE PAD a real 4-slot glowing floor grid (SLOT 1, SLOT 2, SLOT 3, SLOT 4) with a big 3D RACE! hologram spinning above it.
159. Add a SERVER FRENZY visual meter light-bar running up the Jumbotron pillars that fills physically as the server approaches 50,000 destruction.
160. Keep Hub part count lightweight (CanQuery=false, CastShadow=false on small props) so returning to the hub never stutters on mobile.

### Section 6 — Rocket Garage & Visual Morphing Overhaul (rows 161–190)

161. Fix the tiny, cropped 3D Rocket inside the Garage ViewportFrame (1:14–1:30, 2:22, 2:40) — adjust Camera.CFrame and FOV (~40°) so the full rocket fills ~75% of the preview window vertically with breathing room top and bottom.
162. Add studio 3-point lighting + a rotating turntable disc inside the Garage ViewportFrame so metallic fins, nose cones, and skins gleam instead of looking flat.
163. Sync the Garage 3D model 1:1 with the In-Flight 3D rocket model — right now the Garage shows a vertical white/blue/orange cylinder (1:14–1:30) while flight shows a wide cyan-winged plane/torpedo (1:48–2:14).
164. Fix the frozen SPLASH: 0.0 stat pill (1:14–1:30, 2:22, 2:40) — wire it to actual Warhead splash radius (or display DMG / MASS / SPLASH accurately across all tabs).
165. Show all 6 core rocket stats cleanly in the left panel (FUEL, HULL, SPEED, DAMAGE, TURN, MAGNET) using compact 2×3 stat pills that ALL update live when buying upgrades.
166. Add live green +delta stat previews (e.g., SPEED: 56 -> 64 (+8)) when tapping/selecting an upgrade card so players immediately feel what each purchase improves.
167. Expose ALL upgrade lines in every track — fix the missing lines causing WARHEAD 30/50 and GUIDANCE 20/40 to look stuck when all visible cards say MAXED (1:26–1:30).
168. Add a visible scrollbar and subtle bottom fade gradient on the right-hand upgrade list so players know to scroll down for lines 3, 4, and 5.
169. Add an unmistakable bolt-on VFX flash + wrench/power-up chime inside the 3D ViewportFrame whenever you buy a level.
170. Make visual rocket morphing genuinely dramatic across all 4 tracks: Engine: Larger twin/quad thruster bells, side booster pods, glowing intake vents. Hull: Thick riveted nose armor, welded fuselage ribs, glowing ablative shield plates. Warhead: Heavy spiked/armored ramming prow, glowing payload core bands, shockwave emitters. Guidance: Swept aerodynamic delta fins, front canard winglets, vectoring thruster flaps.
171. Fix TIER MILESTONE progress bar math — tie the star count directly to actual track levels (e.g., 17 / 40) with clickable milestone nodes at 10, 20, 30, 40.
172. Wire the ? info button on the TIER MILESTONE banner (1:14–1:30) to open a clean modal listing all 4 qualitative behaviors for that track (LOCKED vs. UNLOCKED) and what each does.
173. Show a celebratory "NEW ABILITY UNLOCKED!" banner the moment you cross a qualitative tier threshold (AFTERBURNER, THERMAL SURGE, ABLATIVE PLATING, IGNITION, CORE LOCK).
174. Add a SPECIALIZATION CORE selector slot in the Garage (pick 1 active build identity per Loadout: Endurance, Ram, Ricochet, Speed) to guarantee build divergence.
175. Make BUY 1x / BUY MAX clearly display the level jump (BUY +1 • 1,025, BUY +4 • 4,350) using the new Rubble brick icon (not R).
176. Add a BUY +5 step or keep BUY 1x / BUY MAX snappy with a single server remote per click (zero rate_limited errors).
177. Dim unaffordable BUY buttons cleanly (muted gray-red button + red price text) and allow tapping them to offer a quick link to Rubble Packs.
178. Give MAXED cards a sleek gold shimmer frame and move maxed lines to the bottom of the scroll list (or collapse them slightly) so unmaxed upgrades stay front-and-center.
179. Add a Rocket Tier Evolution progress bar right under Apex Demolition ICBM (Tier 4) showing total levels needed to evolve from Tier 0 → 1 → 2 → 3 → 4 → 5.
180. Add a COSMETICS / EQUIP quick-toggle inside the Garage so players can swap their owned Skins, Trails, Shatter FX, and Horns while looking at their 3D rocket preview.
181. Make Loadout Presets (BUILD 1, BUILD 2, +4 LOADOUTS) genuinely useful — let each Loadout save its active Specialization Core, equipped Skin/Trail, and track preset, with a 1-tap RENAME / ICON picker.
182. Add track completion indicators on the 4 top tabs — e.g., ENGINE ✓ (gold check when 100% maxed), WARHEAD 30/50 (accurate live fraction).
183. Tint the right-side upgrade panel subtly to match the active track color (amber Engine, cyan Hull, crimson Warhead, emerald Guidance).
184. Upgrade every upgrade card's left icon — replace tiny crude shapes with crisp, unified flat-vector PNG icons (fuel tank, flame, turbo gauge, battery, shield, armor plate, magnet, air-brake, ricochet arrow, explosion).
185. Add a small NEXT LEVEL EFFECT delta string on every card (e.g., 320 Fuel → 350 Fuel (+30) instead of just 320 Fuel (+10)).
186. Separate LAUNCH FROM GARAGE! clearly from the Loadout buttons with extra vertical padding so thumbs don't mis-tap Loadouts while hitting Launch.
187. Add a RESET / RESPEC option (free or small Rubble fee) if you implement a Build Budget system so players can freely experiment with Ram vs. Ricochet vs. Speed builds.
188. Keep the Garage Rubble counter animated (smoothly rolling down when you spend Rubble) with a subtle coin/rubble spend sound.
189. Ensure BACK TO HUB smoothly transitions the camera back to your character without a jarring black flash.
190. Remove the stray Roblox topbar overlap on ROCKET GARAGE across shorter mobile screens by applying GuiService:GetGuiInset().

### Section 7 — Cosmetic Shop, Previews & Retention Meta (rows 191–215)

191. Replace the tiny 2D placeholder circles/icons on every Shop row (0:04–0:06: HAZARD STRIPE SKIN, SOLID GOLD ROCKET SKIN, FLAME TRAIL) with crisp spinning 3D ViewportFrame thumbnails.
192. Fix the broken zoomed-in 3D LIVE PREVIEW for HAZARD STRIPE SKIN (0:08) — pull the preview camera back so the entire rocket fits cleanly inside the frame with drag-to-spin and studio lighting.
193. Build real animated previews for Trails, Shatter FX, and Audio inside 3D LIVE PREVIEW: Trails: Show the rocket banking through a mini looping starfield/canyon with the actual particle/ribbon trail streaming behind it. Shatter FX: Play a looping 1.5-second shatter demo with the comic starburst (BOOM!, KABOOM!, NEON GRID, CONFETTI) and sound. Audio / Horns: Add a big PLAY SOUND button that plays the exact thruster roar or launch horn.
194. Fix the COSMETIC SHOP 2-column or scrollable grid so FLAME TRAIL and lower items never clip and players see 4–6 cosmetics at a glance.
195. Design at least 6 genuinely awesome Rocket Skins (Hazard Stripe, Solid Gold, Chrome Stealth, Magma Lava, Cyber Neon, Shark Mouth) with real material contrast (Metal, Neon, Glass, Decal)—not flat single-color repaints.
196. Design at least 5 layered Rocket Trails (Flame Embers, Plasma Arcs, Rainbow Prism Ribbon, Golden Sparkles, Dark Smoke & Lightning).
197. Design at least 4 Impact / Shatter FX packs (Comic BOOM!/KABOOM!, Neon Cyber Grid, Golden Shockwave, Party Confetti) using real stylized PNG starbursts instead of tilted yellow rectangles.
198. Design at least 4 Launch Horns / Thruster Audio packs (Jet Afterburner, Sci-Fi Plasma Hum, Airhorn Blast, Train Whistle).
199. Add clear Rarity Tiers (RARE Blue, EPIC Purple, LEGENDARY Gold, MYTHIC Rainbow) with matching glowing card borders.
200. Add an EQUIPPED / OWNED filter & instant EQUIP button right inside the Shop so players can immediately equip what they just bought.
201. Split DAILY/CODES (0:04) into clean, prominent features — a 7-Day Daily Login Streak Calendar (Days 1–6 escalating Rubble/boosts, Day 7 free exclusive Skin) + a clean REDEEM CODE input box with instant feedback ("Code Redeemed: +500 RBL!").
202. Launch with 2–3 working starter Redeem Codes (e.g., LAUNCH, ROCKET, DEMOLISH) ready to post in the Roblox experience description and social channels.
203. Add free unlockable Milestone Cosmetics (e.g., "1,000m Pilot Skin", "100 Cores Shatter FX", "Condemn Lv1 Aura") so free players also engage with cosmetics and get hooked on collecting them.
204. Ensure the CONTRACTS modal shows real, working progress bars for all 3 active contracts (Destroy 2 Fuel Tankers, Destroy 2 High-Value Cores, Detonate 2 Propane Depots, Shatter 25 Glass Panels, Reach 5x Chain, Fly 1,000m, Finish 1 Race).
205. Add a 1x FREE DAILY REROLL button on each Contract card.
206. Add a CONTRACT STREAK CRATE bar at the bottom of the Contracts modal (Complete 3 Contracts → Bonus +400 RBL!).
207. Give DAILY COURSE its own dedicated pre-launch modal (don't cram it into Contracts) showing Today's Seed Name, Top 10 Global Leaderboard, Your Best Today, Daily Threshold Reward, and a big FLY DAILY COURSE (MAXED LOANER) button.
208. Ensure the CONDEMN! modal has unmistakable CONDEMN NOW (+25% FOREVER) and CANCEL buttons, a 3D ViewportFrame of the glowing Condemn Aura on your rocket, and a clear Before/After table.
209. Add a BADGES / ACHIEVEMENTS tab tracking Roblox Badges (First Flight, 1,000m Club, 5,000m Legend, 5x Chain Master, First Condemn, Race Champion) with progress bars.
210. Add a subtle LIMITED / FEATURED tag on 1 rotating cosmetic per week to create urgency.
211. Add a TRY BEFORE YOU BUY 1-run free trial (optional, once per day) for a featured cosmetic pedestal in the hub—letting a kid fly 1 run with a Legendary Trail massively boosts conversion.
212. Ensure all cosmetic prices sit cleanly in Roblox sweet spots (Horns 29–79, Trails/FX 49–199, Skins 49–299, Starter Pack 59, Passes 119–249).
213. Add a "NEW!" badge on newly added Live-Ops cosmetics when you ship your pre-built Week 2 and Week 4 updates.
214. Verify every cosmetic skin preserves all 4 tracks' morphed 3D fittings (armor, boosters, warhead fins, stabilizers) so buying a skin never hides your upgrades.
215. Add a GIFT COSMETIC button inside the 3D Preview modal so friends in the hub can gift skins/trails to each other.

### Section 8 — Third-Person Rocket, Camera & Flight Feel (rows 216–245)

216. Fix the awkward rear-tube camera angle (1:48–2:14, 2:30–2:36) — currently the camera stares straight down a giant dark gray hollow nozzle that looks like a drainpipe. Raise the camera slightly higher above the rocket's spine so you see its sleek dorsal silhouette, wings, nose cone, and the canyon ahead.
217. Restore a gorgeous, volumetric thruster flame — at 1:48–2:36, the nozzle looks almost completely dark/unlit! Add a crisp glowing inner plasma cone, animated orange/cyan outer flame, and tapered smoke/ember particles angled slightly away from the lens.
218. Redesign the wide, stiff cyan-winged rocket model (1:48–2:14) — replace the flat cyan planks with sleek swept-back rocket fins, metallic trim, glowing engine pods, and distinct silhouettes across Tiers 0–4 (Cardboard Bottle → Riveted Tin → Twin-Thruster Street Rod → Armored Rammer → Apex ICBM).
219. Remove the giant solid red circle on the ground under the rocket at IGNITION! (0:26) — replace with a soft, subtle dark translucent drop-shadow directly below the rocket (plus a thin red altitude warning ring only when within 12 studs of lethal ground contact).
220. Fix #1 GHOST floating text blocking your forward aim (0:44, 0:54, 0:56, 1:00) — shrink the ghost tag by 60%, move it cleanly above the golden ghost rocket, and hide it completely whenever the ghost is within 25 studs of your nose.
221. Make the #1 GHOST rocket itself unmistakably readable — render it as a sleek translucent golden wireframe/hologram rocket with a dotted golden ribbon trail so racing it on Course of the Day feels thrilling.
222. Project a crisp, translucent 3D Aiming Reticle ~45 studs ahead of the rocket's nose — align it accurately with the rocket's forward flight vector so third-person aiming at cores and fuel cells feels surgical.
223. Add spring-damped lateral & vertical camera lag so the rocket naturally shifts left/right/up/down in frame during hard maneuvers, selling speed and weight.
224. Add subtle camera banking (5–7° roll) paired with crisp 25–35° rocket roll when steering left/right.
225. Add crisp rocket nose-pitch animation when climbing and diving so altitude changes feel like piloting a jet.
226. Add dynamic FOV scaling (70° cruise → 84° full throttle → 64° air-brake) + subtle peripheral wind-streak speed lines above 100 m/s.
227. Make THROTTLE feel noticeably punchier — add visible glowing shock diamonds / afterburner rings behind the nozzle and a louder turbine pitch rise when held.
228. Make AIR-BRAKE feel noticeably sharper — animate rear brake flaps opening, emit crisp blue reverse-thrust puffs, and apply stronger deceleration so players actually use it to line up tight cores.
229. Add a 1.0-second cinematic launch pad takeoff when hitting LAUNCH! or FLY AGAIN (rocket blasts off the concrete pad with smoke while the chase camera sweeps smoothly behind it) instead of spawning mid-air inside a wooden arch (0:26, 0:44).
230. Add a 0.6-second dramatic crash / spin-out beat when Hull hits 0% or you auger into the ground (fiery wreck tumbling with smoke while camera pulls back slightly) before opening RUN COMPLETE.
231. Add a 0.75-second sputtering "engine-out glide" when Fuel hits 0% (wobbling nose, coughing black exhaust puffs, GLIDE! indicator) so players get tense photo-finishes coasting into one last fuel cell or core.
232. Make broken debris turn semi-transparent / ignore camera occlusion within 14 studs of the lens (fixes the giant wood plank slamming into the camera at 0:36).
233. Show progressive visual damage on the rocket in flight — white smoke trail below 66% hull, sparking flames + dark smoke below 33% hull, sputtering black puffs below 15% fuel.
234. Add gentle auto-leveling when the player releases the left steer stick so the rocket stabilizes cleanly horizontally instead of drifting into the asphalt.
235. Use an exponential steering response curve (fine precision near stick center, fast hard banking at outer edge) for comfortable phone thumb control.
236. Add a crisp visual & tactile feedback pulse whenever a Tier Behavior fires — cyan nose flash on ABLATIVE PLATING absorb, expanding pulse ring on SHOCKWAVE, glowing orange tip on IGNITION, lock-on reticle snap on CORE LOCK.
237. Add a subtle ground-skim dust/spark wake when flying within 10 studs of the canyon road at high speed.
238. Add a soft-deflection spark + gentle camera nudge when grazing the invisible left/right/top flight boundaries.
239. Ensure rocket-mounted wingtip ribbons (2:16) stay sleek and tapered instead of stretching infinitely straight back like stiff laser beams.
240. Add a brief SONIC BOOM white vapor cone around the nose when crossing Mach 1+ with AFTERBURNER.
241. Lock touch-drag camera rotation completely during flight so accidental right-thumb swipes never spin the chase camera.
242. Add keyboard (WASD / Arrows + Space Throttle + Shift Air-Brake) and Gamepad (Left Stick + RT/LT) parity for Desktop and Console Roblox players.
243. Add a subtle rocket idle hover-bob during the 1-second launch ignition beat.
244. Show a faint glowing CONDEMN AURA helix wrapping around the rocket fuselage for prestiged players.
245. Verify exact swept-spherecast alignment with the 3D rocket nose and wings so every visual graze or direct hit registers accurately with zero ghosting.

### Section 9 — Open-Air Landscape, Skybox & World Architecture (rows 246–275)

246. Replace the flat green grass box walls in Suburbia (0:26, 0:44, 0:50, 0:52, 1:48, 1:50, 2:30) — right now you just painted the brown tunnel walls green! Lower the side banks and open the corridor up to rolling green hills, white fences, and a dense stylized low-poly pine/oak forest tree line.
247. Implement the localized reactive boundary shimmer — keep the flight walls 100% invisible until the rocket drifts within ~15 studs of the side/ceiling, then fade in a sleek localized translucent hex-grid / wind-shear shimmer right at the contact patch (zero full-length glass tunnel lag).
248. Batch all exterior forest trees & hills into pooled low-poly MeshPart clusters (Anchored=true, CanCollide=false, CanTouch=false, CanQuery=false, CastShadow=false, ~10–15 exterior instances per segment) for rock-solid 60 FPS on mobile.
249. Upgrade Downtown background skyscrapers (0:28, 0:32, 0:56, 0:58, 1:06, 1:56, 1:58, 2:12, 2:14) — replace the monotonous dark-gray boxes with uniform glowing cyan window squares; vary skyscraper heights, roof spires, setbacks, and muted architectural color palettes (slate, warm concrete, teal glass, brick) with selective lit windows.
250. Replace the flat blue-gray concrete walls & repetitive yellow T-poles in Construction (1:00, 1:04, 2:00–2:10) with open sunlit hillsides, silhouetted tower cranes, steel lattice girders, and elevated highway overpasses outside the lane.
251. Add a stylized daytime cloud skybox with a bright sun and distant mountain/city horizon silhouettes instead of the flat cyan backdrop.
252. Tune Lighting Atmosphere haze & glare so the far end of the canyon blends smoothly into atmospheric perspective instead of ending in a hard square cutout (0:28, 1:56, 2:12).
253. Add smooth scale/fog fade-in on newly generated far segments so buildings never pop into view abruptly.
254. Shift sun angle and ambient lighting tint smoothly per theme stretch (bright morning Suburbia → warm midday Main Street → dusty amber Construction → golden-hour Downtown → dramatic sunset Deep Bands).
255. Upgrade destructible building architecture — replace the repetitive 2-pillar wooden "table / archway" frames (0:26, 0:34, 0:44, 0:54, 1:02, 2:08) with varied multi-story silhouettes: pitched-roof suburban homes, colorful Main Street storefronts with awnings, steel scaffolding towers, multi-bay warehouses, and skybridge arches.
256. Replace the giant plain white spheres used as Landmark Cores (0:32, 1:04, 1:08, 2:06, 2:36) with recognizable 3D models: red-and-white water towers on stilts, steel bank vaults, satellite radar dishes, and glowing power reactors.
257. Eliminate awkward solid orange/yellow giant roof slabs (0:46, 0:50, 0:52, 2:30, 2:36) that fill half the screen like untextured blocks; add proper roof trims, parapets, AC units, and skylights.
258. Eliminate floating disconnected structural pieces (2:02, 2:06) — every upper deck or skybridge must rest on visible support columns or side piers.
259. Make Glass, Wood, Stone, and Steel unmistakably distinct at 110 m/s: Glass: Glossy cyan-tinted panes with crisp dark window mullions. Wood: Warm textured timber planks with framing trim. Stone: Chunky beveled gray brick/concrete blocks. Steel: Dark riveted industrial girders with yellow-and-black hazard stripes.
260. Add non-colliding roadside dressing along the corridor curbs — sidewalks, curbs, streetlamps, trees, fire hydrants, traffic cones, crosswalks, and boxy parked cars to amplify scale and speed.
261. Upgrade the asphalt canyon road — add worn asphalt grain, crisp center dashes, yellow/white edge stripes, and painted distance markers (500m, 1000m, 1500m — the 1500m tarmac text at 1:08 is awesome, make it crisper and repeat every 500m!).
262. Build memorable Landmark Set-Pieces every ~400m — suspension bridge arches (like your thumbnail!), twin-tower skybridges, refinery tank farms, clocktowers, and giant rooftop billboards.
263. Add intentional "breather" clearings between dense clusters so players can read upcoming fuel beacons and plan their chain route.
264. Increase verticality across stretches — pair low street-level storefronts with high aerial catwalks and overhead truss bridges so players actively steer up and down.
265. Design explicit risk-priced target pockets — place high-value Cores or Fuel Cells inside glass storefronts or right behind breakable brick walls so players weigh hull cost vs. reward.
266. Prevent procedural building-to-building clipping (visible overlapping columns/slabs at 0:52, 1:06, 2:12).
267. Keep the first 150m teaching stretch wide and inviting — sunlit Suburbia avenue, bright glass archways directly on center line, and an unmistakable Fuel Cell beacon right ahead.
268. Use color/value contrast intentionally — keep exterior hills/trees/skylines slightly softer so destructible foreground structures, red explosives, and glowing pickups pop immediately.
269. Add subtle zero-physics background animation — slowly rotating distant tower cranes and blinking red rooftop aircraft beacons in Downtown.
270. Enable selective directional CastShadow on major foreground buildings (on High graphics) so the canyon road has crisp sunlight-and-shadow depth.
271. Ensure the endless generator NEVER stops spawning segments in Solo, Daily Course, or Races (fixing the 2:16 empty-sky bug).
272. Add theme-specific road transitions (quiet suburban asphalt → brick Main Street crosswalks → dusty concrete Construction → sleek 4-lane Downtown avenue).
273. Add glowing yellow-and-black painted weak-point support beams on tall towers so players can visually spot where to hit for a cascading collapse.
274. Pool and recycle canyon road slabs and exterior scenery chunks rather than instantiating/destroying thousands of parts per run to eliminate GC frame spikes.
275. Verify Lighting.GlobalShadows and BloomEffect thresholds so white/yellow emissives glow cleanly without white-washing the screen.

### Section 10 — Pickups, Updrafts, Distance Gates & VFX/Audio Juice (rows 276–305)

276. Replace the giant opaque yellow horizontal Distance Gate bar (0:50, 0:52, 1:46, 2:30) — it STILL blocks the upper viewport like a glitch! Replace it with a sleek, thin translucent holographic archway at the canyon edges with a crisp overhead banner (YOUR BEST • 2,500m or KING @Alex • 3,100m) that shatters into glowing pixels when you fly through it.
277. Replace flat 2D pickup icons (Star at 0:36/2:30, Shield at 1:46/2:30, Fuel at 1:58/2:06) with chunky, bobbing, spinning 3D stylized models: Fuel Cell: Bright neon-lime/orange 3D Jerrycan / Energy Cell. Shield Cell: Electric cyan 3D Hexagonal Shield. Score Bonus: Spinning 3D Gold Star / Rubble Crate.
278. Add a tall, thin vertical light-pillar beacon above every Fuel Cell (lime-orange) and Shield Cell (cyan) visible from 250+ studs over rooftops so players never wonder where fuel/boosts are.
279. Add crisp, small distance-scaled floating icon badges above Fuel and Shield beacons (gas can / shield icon — no cluttered text) that fade cleanly as you approach.
280. Model Destructible Fuel Tankers as unmistakable 3D cylindrical red-and-white hazard tanker trucks/barrels with a bold fuel decal and pulsing green/orange base ring.
281. Model Destructible Shield Depots as unmistakable 3D blue capacitor crates with a glowing core and shield decal.
282. Model Propane / Explosive Depots as unmistakable bright red hazard barrel clusters with flame decals and a faint red ground blast ring.
283. Make Updrafts / Boost Columns unmistakably clear (currently faint white ribbons at 0:26, 0:44, 1:52–1:54, 2:06) — combine bold swirling cyan-white wind helices with bright animated rising chevron arrows (▲ ▲ ▲) inside the column, plus a strong tactile upward lift surge and wind-whoosh SFX.
284. Shrink and declutter floating red Bullseye Core icons — fade them in only within 160 studs and hide them within 25 studs so you see the actual 3D Landmark Core.
285. Replace the tilted flat yellow KABOOM! +448 R rectangle (0:58) and clipped CRUNCH! text (0:36) with stylized comic-book starburst PNGs (BOOM!, CRUNCH!, KABOOM!, SHATTER!), capped to 1 active at a time with a punchy 0.4s elastic pop-and-fade.
286. Replace crude black X crack textures with real stylized fracture decals — spiderweb glass cracks, splintered wood cracks, and deep stone/steel fissures at 66% and 33% health.
287. Merge rapid simultaneous panel-hit popups into one punchy cumulative structure popup (+385 RBL (5x)) so numbers don't pile into unreadable clumps.
288. Add true cascading structural collapses — knocking out a lower load-bearing pillar should visibly tilt and topple upper floors onto adjacent structures.
289. Differentiate shatter VFX per material — sparkling translucent cyan glass shards, spinning wood splinters, gray rubble chunks + dust puffs for stone, bright orange sparks + bent plates for steel.
290. Add a punchy radial fireball + expanding shockwave ring on Propane Depot and Landmark Core detonations.
291. Add 20–30ms client-side micro-hitstop on heavy Stone, Explosive, and Landmark Core breaks so big hits feel weighty.
292. Add directional impulse-scaled camera shake (tiny rattle on glass, medium thump on wood, heavy punch on stone/core/explosions).
293. Animate pickup magnet pull — smoothly curve nearby Fuel/Shield/Score cells right into the rocket's fuselage over 0.2s with glowing energy orbs flying into the tail.
294. Add a brief color-coded screen-edge micro-flash on pickup grab (lime/orange for Fuel, cyan for Shield, gold for Score).
295. Add distinct musical pickup chimes (glug/power-up for Fuel, crystalline hum for Shield, bright chime for Score).
296. Add pitch-escalating musical shatter SFX tied to 1X → 5X CHAIN! (each consecutive hit steps up a pentatonic note).
297. Add distinct material impact audio (crystalline glass shatter, wood snap, sub-bass concrete crumble, metallic steel clang).
298. Add dynamic thruster + rushing wind audio loops whose pitch tracks throttle speed and drops sharply on air-brake.
299. Add an unmistakable engine cough/sputter SFX at ≤15% fuel so players hear the danger without staring at the top-left corner.
300. Add mobile haptics (HapticService) — light tick on glass, heavy thud on stone/core, rhythmic double-pulse on 15% fuel sputter.
301. Shrink debris smoothly to 0 scale over the final 0.4s of its 2s lifetime instead of abruptly vanishing in mid-air.
302. Add occasional high-altitude "Sky Bonus Rings" above tall towers to reward players who ride Updrafts high into the canyon.
303. Add a subtle glowing cyan shield shimmer on the rocket's nose while ABLATIVE PLATING is charged and ready.
304. Ensure pickup collection hitboxes have a forgiving +20% margin over visual size so high-speed fly-bys feel fair.
305. Add a LOW DEBRIS setting (tied to GRAPHICS: LOW) that halves particle counts and caps awake debris at 75 parts for older phones.

### Section 11 — Pre-Publish QA, SelfTests, Performance & Launch Readiness (rows 306–325)

306. Wipe all dev/SelfTest DataStore profiles & leaderboards before flipping Public so 7,490m, 176,915 Score, and 65,170 R dev residue never pollutes live launch leaderboards.
307. Add a CI SelfTest asserting Contract progression — smash 2 Fuel Tankers, 2 Cores, and 2 Propane Depots in sandbox and assert all 3 Contract counters reach 2/2 and pay the exact single-multiplied Rubble amount (fixing the 4x mismatch).
308. Add a CI SelfTest asserting Race completeness — spawn 2+ racers (and AI bots), simulate 3,000m of flight (no empty-sky cutoff), assert first-hit damage claims once, assert fuel cells refill all racers, and assert Podium Results return sorted ranks + bonuses.
309. Add a CI SelfTest asserting Emergency Refuel triggers on BOTH Fuel 0% and Hull 0% in Normal runs, and is strictly rejected in Daily Course and Races.
310. Add a CI SelfTest asserting Economy pacing — verify a brand-new player takes ≥1 run for Upgrade 1, ≥15–20 runs to max a single track, and cannot max all 4 tracks in 2–3 runs.
311. Add a CI SelfTest asserting WARHEAD and GUIDANCE tab denominators match the exact count of rendered upgrade cards × max level per card.
312. Add a CI SelfTest asserting 5X CHAIN! timer decay resets cleanly to 1X after >3.0s without an impact.
313. Add a CI SelfTest asserting Hull takes meaningful net damage on deep-band Stone/Steel strikes even with max Hull + Nano-Hull Patch.
314. Add a CI SelfTest asserting zero currency string uses bare " R" (all Rubble labels use the new icon/abbreviation, all Robux labels use the Robux symbol).
315. Add a CI SelfTest asserting exterior scenery performance flags (Anchored=true, CanCollide/CanTouch/CanQuery/CastShadow=false, pooled instance count within budget).
316. Add a CI SelfTest asserting UPGRADE READY! and the Garage red dot evaluate to false when all tracks are maxed.
317. Verify all Creator Hub monetization items (Game Passes + Developer Products) are created, active, and priced identically to the approved §8 table.
318. Complete the Roblox Content Maturity Questionnaire (Ages 9+ / Mild, comic bloodless destruction of empty structures) in Creator Hub.
319. Upload your final Discovery Assets — the 1:1 square Icon (DEMOLITION DAY rocket smashing brick wall) and both 16:9 Thumbnails (Hero Endless Rocket Run + 2v2 & FFA Multiplayer Races) into Creator Hub.
320. Write a crisp, kid-friendly Roblox Experience Description highlighting Endless Rocket Runs, 4 Upgrade Tracks, 2v2 & FFA Races, Daily Course, and your Launch Redeem Codes.
321. Verify TextService:FilterStringAsync on any user-entered text (e.g., Loadout names, Party names) and verify zero external links anywhere in-game.
322. Run a 10-minute stress test on a mid/low-tier Android phone verifying locked 55–60 FPS across Suburbia → Main Street → Construction → Downtown with active debris collapses and 4+ racers.
323. Run a brand-new fresh-account blind playtest (Run 1 → Run 5) confirming zero confusion: teaching stretch works, Run 1 affords Upgrade 1, Starter Pack offers after Run 3, Emergency Refuel pops on crash, and 2v2/FFA bot race plays smoothly to a real Podium.
324. Verify all 5 AnalyticsService custom events (SessionStart, RunStart, RunEnd, Economy/Monetization, Breadcrumbs) are firing cleanly in Creator Analytics Session Browser.
325. Pre-stage Update #1 and Update #2 (e.g., Week 2: New Volcano/Industrial Theme + 2 Skins; Week 4: Giant Boss Landmark Core Event) so your post-launch live-ops cadence ships on schedule without scrambling.

## Top 7 "Must-Fix Before Publish" Blockers (Michael's gating list)

1. Currency distinction (rows 1–3): Replace R with a Rubble brick icon (RBL) and use Roblox's Robux icon for Robux everywhere.
2. Economy rebalance (rows 26–33): Stop 2-run maxing, fix WARHEAD 30/50 & GUIDANCE 20/40 missing lines, fix the 12/12 ★ milestone bug, and fix the 4x Contract payout discrepancy.
3. Multiplayer Races actually working (rows 56–68): Spawn real rivals/AI bots, fix the 1,498m empty-sky track cutoff, and build the actual ranked Podium Results screen.
4. Emergency Refuel & Mode clarity (rows 4–10): Trigger Emergency Refuel on both Hull 0% and Fuel 0% in Normal runs, and fix FLY AGAIN trapping you in Daily Course.
5. UI overlaps & broken systems (rows 91–101, 35): Fix +3% FUEL/+100% HULL bar smears, TRAILS & FXPASSES & CLOSE overlaps, unpaused Settings covering Throttle, Run Complete hiding top stats, and broken Tanker/Propane contract tracking.
6. 3D Hub & Rocket polish (rows 126–135, 161–163, 216–218): Put the real #1 avatar on the podium, fix the yellow head-block crown, populate empty Pedestals #3 & #4, fix the hollow-tube rocket camera + missing exhaust flame, and zoom the Garage/Shop ViewportFrames.
7. Open-air landscape & pickup beacons (rows 246–250, 276–283): Replace green box walls with low-poly forests/hills, kill the giant yellow Distance Gate bar, and add 3D Jerrycan/Hex-Shield pickups with vertical light beacons + wind-chevron Updrafts.
