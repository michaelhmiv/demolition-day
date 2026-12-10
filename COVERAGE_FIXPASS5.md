# Demolition Day — Fix Pass 5 (v2.5) Coverage — 350 rows

Close each row: (a) implemented + verified (evidence named) · (b) implemented with a stated deviation for Michael's ruling · (c) blocked with evidence. No silent drops.

| # | Item | Status | Evidence / deviation / blocker |
|---|------|--------|-------------------------------|
| 1 | Color-shift the left Fuel reticle arc smoothly from bright orange (100–50%)… | (a) | ReticleHud fuelArcBand/fuelArcColorRgb/fuelArcPulse pure rules (bright orange at 50pct+, pulsing amber 49-25pct, flashing crimson under 25pct); RunHudSurface FuelArcSeg left-arc segments plus top fuel bar share the band; tests/v25_reticle_hud.spec.lua item 1 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 2 | Segment the right Hull reticle arc into 3 visual notches (66%… | (a) | ReticleHud.hullNotchFractions 0.66/0.33 with HullNotch ticks on the right arc and segmented HullArcSeg fill; spec item 2 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 3 | Add a thin bottom-curve Air-Brake Capacitor arc directly under the reticle… | (b) | Bottom AirBrakeCapacitorArc segments fade in only while holding AIR-BRAKE or during lockout, driven by ReticleHud stepCapacitor (3s drain); spec items 3/23 case PASS for the display rules. Deviation: charge is a HUD-side display estimate from server airBrakeActive (state.airBrakeChargeRatio is preferred when present); server-side lockout enforcement is item 326 in a later slice, so braking is not blocked yet. |
| 4 | Animate a brief inward "tick" on the reticle crosshair whenever your… | (a) | Hitmarker diagonal ticks animate inward via ReticleHud.hitmarkerOffsetPx (larger for cores), wired ClientBootstrap ImpactResolved to HudController.triggerHitmarker to RunHudSurface; spec items 4/5 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 5 | Turn the reticle crosshair gold for 0.15s on Weak-Point / Core… | (a) | ReticleHud.hitmarkerKind/ColorRgb: gold for core and weak-point hits, cyan for ricochet, applied to crosshair ticks for 0.15s; server DamageModel outcome gained isCorePart/isWeakPoint flags; spec items 4/5 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 6 | Add a subtle translucent speed-chevron ring inside the reticle that expands… | (a) | SpeedChevronRing UIScale driven by ReticleHud.chevronRingScale from live throttle/airBrake state (expands on throttle, contracts on brake); spec items 6-9 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 7 | Show a tiny floating +15% / +25% icon pop directly beside… | (a) | ReticleFuelPop beside the left Fuel arc shows ReticleHud.fuelPopText percent (applied over last maxFuel, e.g. +15% / +25%) from triggerPickupFlash; spec items 6-9 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 8 | Show a tiny floating shield-plus icon beside the right Hull arc… | (a) | ReticleShieldPop (+SHIELD) beside the right Hull arc on shield pickup flash and on ablative triggers via ClientBootstrap usedAblative to HudController.triggerShieldPop; spec items 6-9 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 9 | Add a soft top-screen heat-shimmer / tunnel-vision vignette at high THROTTLE… | (a) | ReticleHud.heatShimmerIntensity/Visible threshold 140 m/s drives the top HeatShimmerVignette layer, clearing instantly below threshold; spec items 6-9 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 10 | Add a directional impact indicator arc (brief red wedge on the… | (a) | ReticleHud.directionalImpactSide/wedge rotation maps the hit normal to left/right/top/bottom red ImpactWedge labels shown 0.35s from triggerHitmarker; spec items 10-13 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 11 | Make the rocket's own wingtip lights act as diegetic status LEDs… | (a) | ReticleHud.wingtipLedState drives WingTipLedL/R neon balls in RocketVisuals.update: solid green healthy, blinking amber under 33pct hull, rapid red strobe under 15pct fuel; spec items 10-13 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 12 | Dim non-essential HUD elements (Settings gear, Distance, Mode pill) to 45%… | (a) | ReticleHud.shouldDimNonEssential/nonEssentialOpacity 0.45 in flight; RunHudSurface applyFlightDim dims Distance and Mode pills, HudController updateFlightDim dims the Settings gear; both restore on Settings pause and run end (race Settings is not a pause, so it stays dimmed until closed); spec items 10-13 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 13 | Add a subtle animated "heartbeat" pulse on the Fuel arc synced… | (a) | ReticleHud.heartbeatScale/heartbeatActive delegate to PickupJuice sputter cough toggle (9Hz, same source as engine sputter audio) under 15pct fuel and drive the fuel arc UIScale; spec items 10-13 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 14 | Show a crisp 1-word status stamp under the reticle for 0.6s… | (b) | ReticleStatusStamp allowlist (GRAZE!, RICOCHET!, CORE BREAK!, DOMINO!) shows 0.6s under the reticle; GRAZE! fires on rooftop scrapes and RICOCHET!/CORE BREAK! via triggerHitmarker; spec items 14-17 case PASS. Deviation: DOMINO! is allowlisted and ready but no domino-collapse event exists until item 51 (later slice), so it cannot fire yet. |
| 15 | Add a vertical ground-proximity ladder (3 tiny tick bars below the… | (a) | ReticleHud.groundLadderState (visible under 15 studs, 3 ticks, red under 6) drives GroundProximityLadder from state.pos altitude; spec items 14-17 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 16 | Add a tiny magnetic-pull tether line (faint glowing dotted beam for… | (a) | ReticleHud.magnetTetherVisible plus EffectsController MagnetTether part stretched rocket-to-pickup while the magnet pull engages, expiring 0.15s after the last pulled frame; spec items 14-17 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 17 | Make the top-right Score pill briefly glow gold whenever you surpass… | (a) | ReticleHud.surpassesPersonalBest/liveRunScore (damage + 2x distance, matching MetaSystem) with GameCore personalBestScore/liveScore state; Score card glows gold for 1s on the crossing tick; spec items 14-17 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 18 | Replace the static 5X CHAIN! bar color with a heat gradient… | (a) | ReticleHud.chainHeatColor heat gradient 1X white, 2X yellow, 3X orange, 4X red-orange, 5X gold-magenta (Pinball 8X stays hottest) applied to chain badge and timer bar; spec items 18-24 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 19 | Add a subtle "chain about to drop" flicker on the CHAIN!… | (a) | ReticleHud.chainFlickerAlpha/Active flickers chain badge and text during the final 0.6s of the chain window; spec items 18-24 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 20 | Add a compact CORE LOCK diamond bracket that smoothly snaps onto… | (a) | ReticleHud.coreLockDiamondVisible (unlocked + air-brake + within 90 studs) drives the HUD CoreLockDiamond and gates the RocketVisuals diamond bracket, which smoothly lerps onto the targeted core in FlightController; spec items 18-24 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 21 | Display a tiny upward-pointing green arrow beside the rocket while actively… | (a) | RocketVisuals UpdraftArrow BillboardGui beside the rocket gated by ReticleHud.updraftArrowVisible; RunCore publishes run.inUpdraft, GameCore sends inUpdraft, FlightController tracks latestInUpdraft; spec items 18-24 plus integration cases PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 22 | Add a clean SHIELD READY / SHIELD BROKEN micro-icon tucked on… | (a) | ReticleHud.shieldIconState (SHIELD READY / SHIELD BROKEN) on the ShieldReadyIcon at the right Hull arc rim from GameCore ablativeEquipped/ablativeAvailable; spec items 18-24 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 23 | Show a crisp OVERHEATED! 2s red flash right inside the AIR-BRAKE… | (b) | OVERHEATED! label inside the AIR-BRAKE button shows for the 2s overheatedRemaining window of the ReticleHud capacitor machine; spec items 3/23 case PASS for the display rules. Deviation: same as item 3 - display-only until item 326 enforces the lockout server-side. |
| 24 | Add a faint translucent NEXT GATE: 180m counter that only fades… | (a) | ReticleHud.nextGateState (visible within 250m, NEXT GATE: Nm text) drives NextGateCounter from GameCore nextGateMeters (own PB and rival-best gates); spec items 18-24 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 25 | Keep a strict "Max 2 Simultaneous Screen Callouts" budget in RunHudSurface.lua… | (a) | ReticleHud.MAX_SIMULTANEOUS_CALLOUTS = 2 with resolveCalloutBudget priority eviction (milestone over contract/gate over district over chain; chain and milestone never evicted); RunHudSurface claimCallout/releaseCallout gates contract, gate, milestone, district-entry and chain slots; spec item 25 case PASS. Full gate green: Lune 165/165 (incl. Monte Carlo anti-infinite), StyLua check clean, Selene 0 errors 0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 26 | Reward "Air-Brake Feathering" — releasing AIR-BRAKE before hitting 0% capacitor starts… | (a) | FlightMechanics.stepCapacitor + RunCore.step: feathered release (held to released above 0pct) flags airBrakeFeathered, regens same step at 1.5/s with zero lockout; only a full drain to 0pct sets the 2s overheat. Spec FP5 items 26/27/43/44 plus live RunCore capacitor case PASS (1s hold drains to 2.0s charge, release regens immediately). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 27 | Grant a brief +15% Precision Multiplier during active Air-Brake so using… | (a) | RunCore.reportImpact applies FlightMechanics.airBrakePrecisionMult (1.15) once to core/weak-point effectiveScoreDamage while airBrakeActive; Core Lock keeps its snap flag without stacking a second copy. Spec precision-twin case PASS (braking core pays exactly 1.15x its cruise twin). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 28 | Add a "Near-Miss / Close Shave" micro-bonus — skimming within 4… | (a) | RunCore near-miss scan at flight speed: stone/steel surface gap within 4 studs (FlightMechanics.surfaceGapStuds/isNearMiss, once per part) pays +0.30s capacitor charge (+10pct of the 3s capacitor) and refreshes chain timer +0.5s; CLOSE SHAVE! forwarded GameServer to ClientBootstrap. Spec live near-miss case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 29 | Add "Dive Momentum" — pitching downward converts altitude into free speed… | (a) | Dive Momentum: pitch intent below -4 studs/s converts altitude into up to +18 studs/s target speed with no extra burn, while steep climb (vyIntent above 8) burns up to +12pct more via climbFuelMult in computeFuelBurnPerSec. Spec FP5 items 29/30/46/47 case PASS; level cruise burn unchanged for Monte Carlo. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 30 | Add "Ground-Effect Skimming" — flying steadily within 6–10 studs of the… | (a) | Ground-Effect Skimming: steady flight at 6 to 10 studs for 0.5s activates 0.92x fuel burn (8pct saving); RocketVisuals dust wake is enabled by groundEffectActive or the legacy ground-skim gate. Spec FP5 items 29/30/46/47 plus wiring source case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 31 | Add an "Updraft Slingshot" — holding THROTTLE right as you exit… | (a) | Updraft Slingshot: THROTTLE at or above 1.10 with upward vy on thermal-vent exit sets a 1.5s x1.18 horizontal speed burst (slingshotRemaining) with SLINGSHOT! stamp via GameServer. Spec live slingshot case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 32 | Make Ricochet angles predictable and controllable — shallow impacts (<30° off… | (a) | Ricochet angles: HitDetection.impactAngleFromSurfaceDeg/classifyImpactAngle - shallow graze under 30 degrees from the surface plane deflects with 0.35x stone/steel hull cost in DamageModel, mid angles unchanged, head-on over 60 degrees keeps full hull cost. Spec FP5 items 32/35/36 plus shallow-hull twin case PASS (shallow hull is exactly 0.35x head-on). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 33 | Add a 0.35s post-ricochet "Banking Window" (enhanced by Guidance's Vectored tier)… | (a) | Banking Window: any stone/steel deflect/crack ricochet opens a 0.35s window (Guidance Vectored tier extends to 0.5s) with x1.4 steering authority (x1.6 Vectored) applied to turn and pitch in RunCore.step; tick exposes bankingActive to the client visual. Spec banking-window case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 34 | Reward Multi-Bounce Ricochets (DOUBLE BANK!, TRIPLE BANK!) with escalating score multipliers… | (a) | Multi-Bounce rewards: consecutive ricochets (bounceIndex from ricochetCount, gated by ricochetMaxBounces) pay x1.5 DOUBLE BANK! and x2.25 TRIPLE BANK! on effectiveScoreDamage with HUD stamps and doubleBanks/tripleBanks summary counters. Spec live multi-bank case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 35 | Add "Glass Piercing Momentum" — shattering Glass panels with Warhead's Penetration… | (a) | Glass Piercing Momentum: HitDetection.resolveVelocity preserves 100pct velocity on shattered glass when penetrationDampBonus is at least 0.20 (Penetration line about Lv8); below threshold the normal glass damping applies. Spec FP5 items 32/35/36 case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 36 | Add "Roof-Skip" mechanics — grazing a flat rooftop at a shallow… | (a) | Roof-Skip: a shallow roof-kind skim with an up normal in RunCore.step bounces at ROOF_SKIP_BOUNCE_VY 16 (vs 12 scrape) with rooftop grace and ROOF-SKIP! stamp; head-on roof hits do not skip. Spec FP5 items 32/35/36 plus wiring case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 37 | Add a subtle "Stall Buffet" warning if speed ever drops near… | (b) | Deviation: the buffet floor is anchored to the live air-brake target speed (cruise x airBrakeStrength, about 17.9 m/s on a starter build, +5 m/s band) rather than a literal 55 m/s, because the brake target speed itself is about 18 m/s so a 55 m/s band would buffet at ordinary cruise. Implemented server stallBuffetActive tick driving FlightController jitter and RocketVisuals wing wobble. Spec FP5 items 37/38/41/45/47/48/49/50 case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 38 | Allow slight lateral strafe-trim while banking so threading narrow vertical gaps… | (a) | Strafe-trim: while banked (raw steerX beyond 0.25) RunCore adds up to +5 studs/s lateral trim in the bank direction on top of turn rate. Spec live step-math case PASS (vx 37 = turn 32 + trim 5). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 39 | Add a "Launch Boost Timing" mini-skill on the 1-second launch pad… | (a) | Launch Boost Timing: THROTTLE at or above 1.10 inside the first 1.0s claims a once-per-run 2s x1.22 surge at zero fuel burn, with playLaunchBoost sting and LAUNCH BOOST! stamp. Spec live launch-boost case PASS (fuel unchanged, claims once only). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 40 | Prevent accidental ground-crash deaths during the first 3 seconds of a… | (a) | Launch pitch guard: during the first 3.0s below 12 studs altitude vyIntent is floored at +10 so pad exit bends gently upward; guard leaves high altitude and later flight untouched. Spec live guard case PASS (early low dive lifted, survives). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 41 | Add a "Soft Wall-Kick" — grazing the invisible canyon boundary smoothly… | (a) | Soft Wall-Kick: canyon wall bounce rotates heading 8 degrees back toward centre (FlightMechanics.wallKickVelocity, clamped so it never overshoots the centre heading) and persists the delta into the decaying ricochet velocity offset. Spec wall-kick case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 42 | Add a "Core Pierce" bonus — destroying a Landmark Core at… | (a) | Core Pierce: a Landmark-theme core destroyed above 130 m/s collapses the next structure straight ahead in the corridor (gap within 40, lateral within 14) with CORE PIERCE! stamp; exactly 130 m/s and non-landmark cores do not pierce. Spec FP5 items 32/42 case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 43 | Make THROTTLE ramp up over 0.35s rather than snapping instantaneously so… | (a) | THROTTLE ramp: FlightMechanics.stepThrottle slews the server throttle over 0.35s for a full MIN-to-MAX sweep (RunCore throttleSmoothed), never snapping; v24 flight-feel tick expectation updated to the ramped value. Spec FP5 items 26/27/43/44 case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 44 | Make AIR-BRAKE deploy with a crisp 0.15s deceleration bite so short… | (a) | Air-Brake bite: deploy01 slews 0 to 1 in 0.15s (stepBrakeDeploy), interpolating the speed multiplier toward airBrakeStrength so short 0.5s taps bite immediately and release symmetrically. Spec case PASS (full deploy at 0.15s). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 45 | Add a 0.2s input buffer on THROTTLE / AIR-BRAKE transitions so… | (a) | Input buffer: FlightController runs THROTTLE/AIR-BRAKE through FlightMechanics.stepInputBuffer with 0.2s grace and thumb-slide hand-off (a fresh opposite press cancels the other grace, so sliding between buttons never drops input). Spec case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 46 | Cap vertical pitch angles cleanly (±38°) so players can't accidentally flip… | (a) | Pitch cap: RunCore clamps vertical velocity to +/-38 degrees of forward speed (maxPitchVy = speed x tan(38deg)) so one swipe cannot flip or vertically nosedive the rocket. Spec FP5 items 29/30/46/47 case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 47 | Add a "Last-Gasp Glide" pitch assist at 0% fuel that gently… | (a) | Last-Gasp Glide: at 0pct fuel the pitch intent becomes glidePitchAssistVy (halved stick pitch plus a -2.5 level-trim sink) so the 0.75s engine-out glide stays near level toward a nearby fuel cell. Spec case PASS. Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 48 | Make Fuel Cell collection instantly cancel the 0% engine-out glide with… | (a) | Reignition: a fuel-cell grab at exactly 0pct fuel in collectPickup cancels the engine-out glide (fuel above 0 stops the countdown and grace resets), grants a +15 m/s kick, and plays playReignitionRoar client-side. Spec reignition case PASS (speed +15, reignitions counted). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 49 | Give CLUTCH SAVE! (grabbing fuel below 5% remaining) a celebratory chime… | (a) | CLUTCH SAVE!: grabbing fuel below 5pct remaining banks a +25 RBL tiny bonus, counts clutchSaves, and fires playClutchSave chime plus CLUTCH SAVE! stamp client-side. Spec case PASS (3pct grab is clutch, half-tank grab is not). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 50 | Expose steering deadzone (0.08) and exponential curve exponent (1.6) in FlightController.lua… | (a) | Steering config exposed in FlightController.lua: STEERING_DEADZONE = 0.08 and STEER_CURVE_EXPONENT = 1.6 with setSteerDeadzone/setSteerCurveExponent/getSteerConfig for fast mobile tuning (client visual curve mirrors it); the canonical server curve FlightFeel.steerCurve uses the same constants. Spec case PASS (inside deadzone steers zero, half-stick 0.3452, full stick 1.0). Full gate green: Lune 174/174 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 51 | Implement "Domino Collapse" chain scoring — when a falling tower slams… | (a) | DamageModel domino slam: a tower losing 3+ parts with 3+ cascade breaks slams its nearest neighbour part within 28 studs at DOMINO_MULT 1.25 with zero extra hull (hullCost identical to the no-neighbour twin; score delta equals victim value x1.25); RunCore counts dominoes into the summary and ClientBootstrap fires the DOMINO! stamp. Spec FP5 items 51/52/74 case PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 52 | Add "Keystone Columns" — give multi-story buildings 1–2 clearly marked yellow-truss… | (a) | Generator marks story-1 supports of 3+ story towers as keystones (1-2 per tower, scan-verified); FieldBuilder paints them neon yellow with diagonal truss decor; breaking one cascades the upper stories via load-bearing deps (usedKeystoneCollapse). Live hand-tower cases PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 53 | Differentiate structural integrity by floor — ground-floor columns are thicker (Stone/Steel),… | (b) | Deviation: the floor ladder steps one grade at a time (steel to stone to wood at story 3+, wood to glass only at story 5+) and ground floors keep the band material built thicker (+0.8 width) instead of forcing Stone/Steel. The full-strength ladder blew the FP4 centre-line payout bands (237 vs the 40-120 starter band in testing); the tuned ladder lands teaching at 86 RBL. Evidence: floorMaterialFor/floorSupportWidth pure asserts plus generator scan (ground supports wider than upper) PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 54 | Add "Shrapnel Splash" on Steel/Stone impacts — heavy Warhead builds blast… | (a) | Shrapnel Splash: heavy Warhead (massClass at least 2.5) stone/steel breaks pre-crack the nearest building 10-40 studs ahead to 66% health / crackState 1 (shrapnelCrackedIds surfaced). Live DamageModel case PASS (ahead wall 300 to 198 hp) plus cone-bound pure asserts. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 55 | Make Glass storefronts shatter into 6–8 clean pre-cut triangular shards rather… | (a) | Glass panels shatter into 6-8 triangular WedgePart shards (glassShardCount/glassShardLayout pure rules by panel area) queued through the progressive-unanchor budget in FieldBuilder instead of the old vanishing square. Spec count/layout asserts plus FieldBuilder source checks PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 56 | Add "Support-Snap" delay (0.12s) before an upper slab drops with a… | (a) | Support-Snap: cascade-broken parts hang 0.12s in the FieldBuilder unanchor queue (delayUntil) while AudioController.playSupportCreak groans (second groan at 0.12s), wired from outcome.cascadeBrokenIds in ClientBootstrap. Pure delay asserts plus wiring source checks PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 57 | Make Wood structures splinter along directional grain (long plank debris spinning… | (a) | Wood breaks splinter into 5 long grain planks spinning outward (splinterLayout angles/spin, deterministic per part); Stone breaks into 6 chunky polygonal WedgePart rubble chunks (rubbleChunkCount), both queued as budget-counted debris in FieldBuilder. Pure layout asserts plus source checks PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 58 | Add "Chain-Reaction Propane Lines" — place 2–3 propane barrels spaced ~25… | (a) | Chain-Reaction Propane Lines: construction/scaffold segments author 3 barrels spaced 25 studs along the segment edge sharing one structureId (generator scan spacing asserts); DamageModel chains same-line barrels within 30 studs so barrel 1 cascades BOOM-BOOM-BOOM (live cascade case PASS, followers break). Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 59 | Make Propane explosions briefly push nearby airborne debris outward for cinematic… | (a) | Propane shockwave: FieldBuilder.pushDebrisFromExplosion shoves live airborne debris outward with distance falloff (DestructionPhysics.debrisPushVelocity), called by GameServer on detonation, with an expanding EffectsController.spawnExplosionPush ring client-side. Pure push asserts plus wiring checks PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 60 | Ensure Propane blast radius never damages the player's Hull if they… | (a) | Safe glancing propane triggers (shallow impact-angle class) set hullCost to 0 and flag safeGlancePropane; head-on detonations still bite. Live twin case PASS (glance 0 hull vs head-on hull positive). Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 61 | Add "Pressurized Water Towers" as a distinct Landmark Core — smashing… | (b) | Deviation: the stilts are the water tower's existing steel legs rather than wood; the burst still washes them out (both legs break in the live case) behind a translucent blue tank visual and a blue splash particle cloud (spawnWaterBurst). Generator variant scan plus live waterBurst case PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 62 | Add "Bank Vault Cores" in Downtown — armored outer shell (requires… | (a) | Bank Vault Cores: alternate Downtown cores are steel bank_vaults gated by vaultCanCrack (speed at least 110, massClass at least 3.0, or Juggernaut Ram); blocked hits deflect at zero damage, cracked vaults pay a +200 gold-burst damage bonus with spawnVaultGoldBurst VFX. Pure gate matrix plus live blocked/fast/Ram cases PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 63 | Add "Rooftop Billboard Frames" — thin, low-hull-cost structures mounted high on… | (a) | Rooftop Billboard Frames spawn high on 3+ story Downtown towers without cores (generator scan), priced at 0.25x hull (live twin ratio assert) with neon frame-edge decor in FieldBuilder, so they shatter cleanly for high-altitude chain extensions. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 64 | Add "Suspended Crane Loads" in Construction — snapping a single crane… | (a) | Suspended Crane Loads: construction mast/jib/cable/suspended-slab assemblies generate across scanned segments (148 of 960 sampled); snapping the cable drops the slab through the building below at zero extra hull (live case: craneLoadDropped, load and tower slab broken) with a spawnCraneDrop cue. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 65 | Add "Shatter-Through Skybridges" — glass-walled skybridges spanning high across Downtown avenues… | (a) | Shatter-Through Skybridges: one glass-walled span per Downtown stretch (segments 6, 12, ...), three glass panels at y=60 on steel posts sharing one structureId (scan finds 3-panel spans), rewarding high-altitude lines with a 3-panel burst via the item-55 shard path. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 66 | Apply Warhead's IGNITION DoT visibly — ignited wood buildings emit rising… | (a) | IGNITION DoT: breaking structural wood with the Warhead Ignition tier starts a single active 2s burn (spawnIgnitionFlames rising flames); BURN ticks bank +15 RBL at +1s/+2s (IGNITION_TICK_SECONDS 1.0) and extend the chain timer partially per tick; summary.burnTicks surfaces the count and burn ticks forward GameServer to ClientBootstrap. Live RunCore case PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 67 | Make Steel girders spark violently and deflect low-Warhead rockets instead of… | (a) | Steel girders: sub-mass-class rockets deflect off steel (reaction deflect, hull charged) with the steelSpark flag driving a violent spawnSteelSpark shower client-side instead of phasing through. Live deflect/spark/hull case PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 68 | Enforce a strict 0.3s per-structure impact cooldown in DamageModel.lua so flying… | (a) | Strict 0.3s per-structure hull-charge cooldown in DamageModel (per-structure last-charge map fed by RunCore.elapsed): live case charges at 10.0s, suppresses hull (damage still applies) at 10.1s with usedImpactCooldown, and charges again at 10.45s. Pure window asserts PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 69 | Add a subtle "Pre-Cracked" visual state on naturally weathered Construction/Downtown ruins… | (a) | Pre-Cracked ruins: a deterministic hash marks about a quarter of eligible Construction/Downtown wall/support/roof non-glass parts; runtimes spawn them at 66% health / crackState 1 and FieldBuilder applies the crack overlay at build so pilots can spot cheap targets. Generator scan plus runtime asserts PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 70 | Ensure falling debris never blocks the player's forward flight hitbox … | (a) | Broken parts join the Debris collision group immediately when queued in FieldBuilder.applyCrackAndBreak (before unanchor wake, glass originals included), and the Projectile x Debris matrix entry is false so debris can never block the rocket hitbox (rocketHitsDebris assert PASS). Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 71 | Ensure Debris CollisionGroup parts don't collide with each other (only with… | (a) | Debris x Debris and Debris x Structure are non-collidable in the balance COLLISION_MATRIX while Debris x Default (canyon floor) stays collidable, cutting debris-debris solver work; debrisCollidesWith asserts PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 72 | Add subtle angular drag to tumbling debris so planks settle naturally… | (a) | Angular drag: FieldBuilder.stepProgressiveUnanchor decays every live debris part's AssemblyAngularVelocity by exp(-1.8*dt) each heartbeat (real dt threaded from GameServer) so planks settle instead of jittering. Pure decay asserts plus wiring checks PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 73 | Cap debris bounce restitution to 0.25 so stone rubble thuds heavily… | (a) | Debris restitution is capped at 0.25 for every material via CustomPhysicalProperties elasticity set from DestructionPhysics.debrisRestitution at wake (stone 0.62 down to 0.25, so rubble thuds). Pure cap asserts over all materials PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 74 | Add a clean "Structure Cleared!" bonus when you destroy ≥75% of… | (b) | Deviation: Structure Cleared! counts only directly/blast-broken mass toward the 75% threshold (load-bearing cascade breaks excluded), so a one-clip support collapse does not farm the +150 bonus and break the FP4 payout bands; a 3+ part building smashed to 75% direct mass pays STRUCTURE_CLEARED_BONUS_RUBBLE exactly once ever. Live case PASS (50% nothing, 75% awards once, never twice). Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 75 | Sync structural collapse seeds deterministically so in 2v2/FFA races, trailing players… | (a) | Deterministic collapse seeds: segment folders carry the shared plan seed and FieldBuilder derives every break's spread/spin from DestructionPhysics.collapseSpread(seed, segmentIndex, partId) with no math.random in the break path, so race trailers see the leader's exact gap. Pure determinism asserts plus source checks PASS. Full gate green: Lune 182/182 incl. Monte Carlo anti-infinite, StyLua check clean, Selene 0 errors/0 warnings, luau-lsp strict 0 errors, Rojo build OK. |
| 76 | Introduce explicit "Split-Lane Forks" every ~350m — left lane = low-risk… | pending | |
| 77 | Add "Slalom Gate" stretches — alternating left/right tower clusters with glowing… | pending | |
| 78 | Add "Over/Under Highway Interchanges" — fly over the deck for an… | pending | |
| 79 | Add a signature "Suburbia Cul-de-Sac" set-piece — a wide cluster of… | pending | |
| 80 | Add a signature "Main Street Clocktower Square" set-piece — a tall… | pending | |
| 81 | Add a signature "Construction Refinery" set-piece — twin crane booms and… | pending | |
| 82 | Add a signature "Downtown Twin Skybridge" set-piece — two massive glass… | pending | |
| 83 | Add a signature "Suspension Bridge Crossing" set-piece (matching your Races thumbnail!)… | pending | |
| 84 | Enforce a "Sightline Rule" in CanyonGenerator.lua — never place a tall… | pending | |
| 85 | Introduce Distance-Band Visual Escalation — Band 1 (0–750m) bright morning; Band… | pending | |
| 86 | Add a "Breather Valley" after every Landmark Set-Piece — 120m of… | pending | |
| 87 | Vary corridor width slightly by theme — Suburbia slightly wider and… | pending | |
| 88 | Add subtle vertical elevation undulations (gentle downhill drops and uphill rises… | pending | |
| 89 | Ensure Updrafts always lead to something worthwhile — place a high-altitude… | pending | |
| 90 | Ensure Fuel Tankers sit on readable "risk-priced" sidelines rather than dead-center,… | pending | |
| 91 | Add "Moving Props" in Band 3+ (e.g., slowly swinging crane wrecking… | pending | |
| 92 | Prevent consecutive repeats of the exact same pickup lane (e.g., 4… | pending | |
| 93 | Add painted directional chevrons on the canyon road leading into major… | pending | |
| 94 | Add "Rubble Mileposts" on the roadside every 250m so players constantly… | pending | |
| 95 | Give each theme stretch distinct roadside foliage/props — Suburbia (pines, mailboxes,… | pending | |
| 96 | Ensure no two Landmark Cores ever spawn within 100 studs of… | pending | |
| 97 | Add a "Deep-Band Steel Gauntlet" archetype (Band 4+) — narrow gaps… | pending | |
| 98 | Add a deterministic "Daily Course Twist" tag (e.g., Glass Rush, Skybridge… | pending | |
| 99 | Validate in generator_quality.spec.lua that every segment has at least 1 collision-free… | pending | |
| 100 | Render a subtle distant landmark silhouette (e.g., a giant bridge or… | pending | |
| 101 | Introduce 4 equippable "Specialization Cores" (1 active per Loadout) so maxed… | pending | |
| 102 | Add Cross-Track Synergy Badges when you level specific track pairs (e.g.,… | pending | |
| 103 | Make Engine's Afterburner visually dramatic — glowing blue-white shock diamonds trailing… | pending | |
| 104 | Make Engine's Thermal Surge visually unmistakable — flying through an Updraft… | pending | |
| 105 | Make Hull's Ablative Plating regenerate once per 1,000m traveled (instead of… | pending | |
| 106 | Cap Hull's Nano-Hull Patch regen strictly to +0.5% / sec ONLY… | pending | |
| 107 | Make Warhead's Shockwave recharge every 5x Chain milestone (e.g., every 10th… | pending | |
| 108 | Make Guidance's Vectored tier visibly articulate the rocket's rear fins as… | pending | |
| 109 | Add a "Build Archetype Label" automatically calculated in the Garage based… | pending | |
| 110 | Add a clean Radar / Spider Chart (or 4-bar visual profile)… | pending | |
| 111 | Allow players to test-fire their Garage Loadout in a 1-tap TEST… | pending | |
| 112 | Add an "Upgrade Recommendation" subtle shimmer on the cheapest high-value track… | pending | |
| 113 | Ensure each of the 4 tracks has clear, non-overlapping visual fittings… | pending | |
| 114 | Add a Tier 5 "Prestige / Apex" visual rocket evolution unlocked… | pending | |
| 115 | Add +2 Max Track Levels per Condemn Prestige (e.g., Condemn 0… | pending | |
| 116 | Add a "Compare Loadouts" quick-view when tapping between BUILD 1, BUILD… | pending | |
| 117 | Save Equipped Cosmetics (Skin, Trail, Shatter FX, Horn) per Loadout so… | pending | |
| 118 | Display each track's next Qualitative Tier Behavior name and icon directly… | pending | |
| 119 | Add a crisp "Build Tip" 1-liner on each Specialization Core (e.g.,… | pending | |
| 120 | Verify in balance.lua that every single upgrade level gives a perceptible… | pending | |
| 121 | Add a "Total Rocket Power / Tier Rank" badge displayed on… | pending | |
| 122 | Ensure Loaner Builds (Daily Course & Equalized Races) let players pick… | pending | |
| 123 | Show a sleek 1-second "Rocket Evolution!" celebration modal with a spinning… | pending | |
| 124 | Allow free unlimited swapping of unlocked Specialization Cores in the hub/garage… | pending | |
| 125 | Add a subtle animated blueprint grid background behind the Garage's 3D… | pending | |
| 126 | Give AI Practice/Backfill Bots distinct personalities and loadouts — Bot_Bulldozer (flies… | pending | |
| 127 | Give AI Bots realistic imperfections (occasional missed pickups, hull wear, fuel… | pending | |
| 128 | Add a "2v2 Team Combo" bonus — if Teammate A cracks… | pending | |
| 129 | Add a "First-Blood Bonus" (+150 score) to whichever racer destroys the… | pending | |
| 130 | Add a massive checkered 2,000m FINISH ARCH with fireworks for Sprint… | pending | |
| 131 | Show a crisp "Drafting / Slipstream" faint wind visual if you… | pending | |
| 132 | Add a live "Rival Ahead / Behind" directional pip along the… | pending | |
| 133 | Highlight the current 1st-place racer in the canyon with a small… | pending | |
| 134 | Add a "Destroyed Building Ghost Outline" — when a rival claims… | pending | |
| 135 | Give Per-Player Tanker Refill Orbs (8s lifetime) an unmistakable pulsing lime-green… | pending | |
| 136 | Add a QUICK JOIN RACE button on the Hub HUD that… | pending | |
| 137 | Support seamless 1v1 Duels — if only 2 players queue and… | pending | |
| 138 | Add a 3-second pre-race "Grid Flyover" camera pan showing all 2–6… | pending | |
| 139 | Display each racer's Rocket Skin & Trail clearly on the Race… | pending | |
| 140 | Award distinct Race Superlatives on the Podium (MOST CORES STOLEN, LONGEST… | pending | |
| 141 | Add a "Race Rating / Division Badge" (Bronze → Silver →… | pending | |
| 142 | Add a COPY PARTY CODE / INVITE ALL HUB button in… | pending | |
| 143 | Automatically balance 2v2 teams by Race Rating / Rocket Tier when… | pending | |
| 144 | Add a 5-second REMATCH VOTE bar (3/4 READY) on the Race… | pending | |
| 145 | Keep Race Podium Rubble payouts strictly competitive with Solo Runs (normal… | pending | |
| 146 | Add a SPECTATE TEAMMATE auto-camera if you crash early in 2v2… | pending | |
| 147 | Add 4 one-tap Quick-Chat Reactions (NICE!, BOOM!, GG!, REMATCH!) on the… | pending | |
| 148 | Add a "Weekly Race Wins" board right inside the Hub Leaderboard… | pending | |
| 149 | Prevent late-joining players from stalling an active Race countdown — lock… | pending | |
| 150 | Add a subtle team-colored HUD border accent (thin 2px Red or… | pending | |
| 151 | Add a live "Hub Launch Bay Takeoff" animation — when any… | pending | |
| 152 | Add an interactive "Target Practice / Mini-Dummy" prop in the hub… | pending | |
| 153 | Add a "Server King Throne / VIP Lounge Pad" overlooking the… | pending | |
| 154 | Display the active SERVER DESTRUCTION co-op milestone physically as a giant… | pending | |
| 155 | Add a "Hall of Records" wall showing your own personal lifetime… | pending | |
| 156 | Add subtle animated clouds and distant circling birds/blimps in the Hub… | pending | |
| 157 | Add a glowing DEMOLITION BLIMP floating above the Hub displaying the… | pending | |
| 158 | Add a warm sunset/daylight lighting polish in the Hub with crisp… | pending | |
| 159 | Place a physical DAILY REWARD glowing supply drop crate right next… | pending | |
| 160 | Place a physical CONTRACTS mission board near the Garage Hangar with… | pending | |
| 161 | Add a "Rocket Inspection" ProximityPrompt on other players' Launch Pads so… | pending | |
| 162 | Add a Hub PHOTO SPOT backdrop (styled with the DEMOLITION DAY… | pending | |
| 163 | Add subtle celebratory fireworks over a player's Launch Pad whenever they… | pending | |
| 164 | Add a Hub FRIEND BONUS glowing link beam or icon when… | pending | |
| 165 | Replace generic hub walkways with crisp asphalt roads, painted crosswalks, and… | pending | |
| 166 | Add glowing chevron floor arrows that light up only during Session… | pending | |
| 167 | Keep the Hub compact (walk time ≤6 seconds between any two… | pending | |
| 168 | Add a 1-tap TELEPORT TO... shortcut via the left HUD icons… | pending | |
| 169 | Add subtle hydraulic steam puffs and blinking runway lights along the… | pending | |
| 170 | Add a "Recent Big Runs" ticker tape scrolling smoothly across the… | pending | |
| 171 | Make the Hub CONDEMN station a dramatic glowing demolition plunger /… | pending | |
| 172 | Add seasonal/event hook slots in HubBuilder.lua (banner poles, sky color preset,… | pending | |
| 173 | Ensure the Hub spawn pad never spawns two players directly on… | pending | |
| 174 | Add a clean INVITE FRIENDS button using Roblox's native SocialService:PromptGameInvite() right… | pending | |
| 175 | Keep Hub ambient music slightly calmer and groovier than the high-energy… | pending | |
| 176 | Add "Nose Art / Decals" as a lightweight cosmetic slot (Shark… | pending | |
| 177 | Add "Custom Explosion / Wreck Styles" (Pixel Shatter, Golden Fireworks, Plasma… | pending | |
| 178 | Add "Hub Launch Pad Skins" (Gold VIP Pad, Neon Cyber Pad,… | pending | |
| 179 | Add "Distance Gate Styles" so your Personal Best gate in other… | pending | |
| 180 | Add a "Cosmetic Collection Progress" bar (12 / 36 COLLECTED) with… | pending | |
| 181 | Give every Rocket Skin distinct PBR / SurfaceAppearance or layered material… | pending | |
| 182 | Ensure SOLID GOLD skin has subtle dark-carbon trim and metallic sheen… | pending | |
| 183 | Ensure LAVA / MAGMA skin has dark cracked obsidian armor plates… | pending | |
| 184 | Ensure CHROME STEALTH skin has matte-black carbon wings with reflective silver-chrome… | pending | |
| 185 | Ensure SHARK MOUTH skin has olive/gray fighter-jet paneling with crisp painted… | pending | |
| 186 | Add a "Randomize Equipped Cosmetics" toggle for players who own 5+… | pending | |
| 187 | Add free "Mastery Skins" earned strictly through gameplay — e.g., Glass… | pending | |
| 188 | Display a tiny "Rarity Shine" sweep animation across Epic/Legendary/Mythic cards in… | pending | |
| 189 | Show "Equipped by X% of Top Pilots" or "POPULAR!" badges on… | pending | |
| 190 | Allow previewing any Rocket Skin directly on your current morphed rocket… | pending | |
| 191 | Add a "Combo Bundle" discount on the Daily Rotating Pedestals (e.g.,… | pending | |
| 192 | Add distinct thruster flame colors tied to Trails (Plasma Trail →… | pending | |
| 193 | Add custom "Chain Level-Up" audio stingers tied to equipped Audio Packs… | pending | |
| 194 | Let VIP Pass owners equip an exclusive animated VIP chat tag… | pending | |
| 195 | Give Condemn Prestige levels escalating visual Rocket Auras — Lv1 subtle… | pending | |
| 196 | Ensure every Comic Shatter FX (BOOM!, KABOOM!, CRUNCH!, POW!) uses crisp… | pending | |
| 197 | Add a "Cosmetic Gift Wrap" animation when a friend gifts you… | pending | |
| 198 | Keep all Shop Preview ViewportFrames running at a smooth 30–60 FPS… | pending | |
| 199 | Add a "Wishlist / Pin" or "Next Milestone Skin" tracker so… | pending | |
| 200 | Guarantee zero stat differences on all cosmetics with an automated unit… | pending | |
| 201 | Time the One-Time Starter Pack (R$59) popup cleanly — trigger it… | pending | |
| 202 | Include a clear "3X VALUE!" visual breakdown on the Starter Pack… | pending | |
| 203 | Make 2x THIS RUN (R$25) feel genuinely exciting — trigger it… | pending | |
| 204 | Add a "Near-Miss Personal Best" copy hook on Emergency Refuel (R$25)… | pending | |
| 205 | Guarantee the 1.5s post-Continue invulnerability bubble + clear 60-stud forward debris… | pending | |
| 206 | Price the 2x Rubble Pass at R$249 with a prominent "LAUNCH… | pending | |
| 207 | Add a 2x Rubble (30 Min) consumable boost (R$39) in the… | pending | |
| 208 | Add a Server-Wide 2x Rubble Frenzy (15m • R$129) thank-you mechanic… | pending | |
| 209 | Scale all Robux Rubble Packs dynamically (Small = 10x avg run… | pending | |
| 210 | Add a subtle "Best Value" gold ribbon on the Large /… | pending | |
| 211 | Ensure Extra Loadout Slots (R$119) clearly advertises its synergy with Specialization… | pending | |
| 212 | Add a PASSES OWNED green checkmark badge on already-purchased Game Passes… | pending | |
| 213 | Support MarketplaceService.PromptGamePassPurchaseFinished live refresh — buying 2x Rubble Pass or VIP… | pending | |
| 214 | Handle ProcessReceipt idempotently with a ring buffer of processed PurchaseIds stored… | pending | |
| 215 | Log every Robux funnel step to AnalyticsService (PromptShown → PromptClicked →… | pending | |
| 216 | Add a clean "Creator Code / Support a Creator" slot inside… | pending | |
| 217 | Ensure no Robux popup ever interrupts active flight (except the intentional… | pending | |
| 218 | Keep all Robux purchase buttons visually uniform — bright emerald or… | pending | |
| 219 | Add a "VIP Daily Bonus" glowing indicator on the Hub HUD… | pending | |
| 220 | Add a "Frenzy Extension" prompt ("+15m More Frenzy • R$129") with… | pending | |
| 221 | Offer a 1-time "First Condemn Celebration Bundle" (R$79) right after a… | pending | |
| 222 | Never gate core gameplay modes (Daily Course, 2v2 Races, FFA Races,… | pending | |
| 223 | Verify Roblox regional pricing / price optimization compatibility by always displaying… | pending | |
| 224 | Add a crisp "Purchase Restored / Applied!" toast whenever a player… | pending | |
| 225 | Include an automated SelfTest verifying ProcessReceipt returns Enum.ProductPurchaseDecision.PurchaseGranted ONLY after ProfileStore… | pending | |
| 226 | Expand the Demolition Contract pool to 18+ varied objectives (Shatter 30… | pending | |
| 227 | Ensure the 3 active Contracts always span 3 different difficulty tiers… | pending | |
| 228 | Add a "Weekly Mega-Contract" (e.g., Demolish 500 Structures or Reach 15,000m… | pending | |
| 229 | Add a "7-Day Login Streak" popup on first daily join with… | pending | |
| 230 | Make the Daily Course feel like an event — display a… | pending | |
| 231 | Add Bronze / Silver / Gold Daily Course Target Medals (e.g.,… | pending | |
| 232 | Save and display your own Personal Best Ghost on Normal Runs… | pending | |
| 233 | Add a "Comeback Welcome Bonus" if a player returns after ≥3… | pending | |
| 234 | Add Roblox Event / Update Countdown signage in the Hub ("NEXT… | pending | |
| 235 | Add an in-game "What's New" compact changelog card shown once per… | pending | |
| 236 | Wire Roblox's native BadgeService to 10 meaningful badges (First Flight, First… | pending | |
| 237 | Add a "Group Member Perk" (+10% Rubble or free "Railside Studio"… | pending | |
| 238 | Add a "Favorite & Like Goal" board in the Hub (e.g.,… | pending | |
| 239 | Ensure NEXT MILESTONE on Run Complete always points to an achievable… | pending | |
| 240 | Add a "Personal Records" tab in the Hub tracking per-theme bests,… | pending | |
| 241 | Build a config-driven LiveEvents.lua table so you can flip on a… | pending | |
| 242 | Pre-stage Update #1 ("Industrial Volcano Stretch + 2 Skins + 3… | pending | |
| 243 | Pre-stage Update #2 ("Boss Mega-Core Event + 2v2 Ranked Seasons") for… | pending | |
| 244 | Add a subtle "Session Goal" nudge if a player is 1… | pending | |
| 245 | Keep Daily Course attempts 100% unlimited and add a 1-tap RETRY… | pending | |
| 246 | Award a small daily "Participation Streak" badge for flying Course of… | pending | |
| 247 | Add a "Friend Beat Your Record!" notification toast on login when… | pending | |
| 248 | Ensure Redeem Codes support expiration dates, max redemptions, and cosmetic rewards… | pending | |
| 249 | Log D1/D7 retention cohorts by first-run outcome (completed_run_1, bought_upgrade_1, tried_race, tried_daily_course)… | pending | |
| 250 | Keep the Run-End → Fly Again transition under 1.2 seconds total—speed… | pending | |
| 251 | Pre-warm a SegmentPool of reusable road slabs, exterior hill/tree clusters, and… | pending | |
| 252 | Use workspace:BulkMoveTo() when repositioning pooled canyon segments, bobbing pickups, and exterior… | pending | |
| 253 | Move pooled unused parts to CFrame.new(0, -10000, 0) instead of toggling… | pending | |
| 254 | Compress steering/throttle network updates — send client flight intent as quantized… | pending | |
| 255 | Use UnreliableRemoteEvent for high-frequency visual telemetry (steering intent, ghost waypoints, rival… | pending | |
| 256 | Throttle rival rocket transform broadcasts in Races to 15 Hz and… | pending | |
| 257 | Enable StreamingEnabled thoughtfully OR keep custom deterministic chunk streaming strictly synced… | pending | |
| 258 | Use Part.CollisionFidelity = Enum.CollisionFidelity.Box on all decorative MeshParts and Hull on… | pending | |
| 259 | Set RenderFidelity = Enum.RenderFidelity.Performance on distant exterior trees and skyline silhouettes.… | pending | |
| 260 | Replace stacked transparent Beam / Part layers on Updrafts with a… | pending | |
| 261 | Ensure every Tween created in EffectsController.lua and RunHudSurface.lua is explicitly :Destroy()ed… | pending | |
| 262 | Audit every RBXScriptConnection per run using a lightweight Maid / Trove… | pending | |
| 263 | Avoid string concatenation inside RenderStepped — only update TextLabel.Text when the… | pending | |
| 264 | Cache UIGradient, UIStroke, and Color3 constants at module load instead of… | pending | |
| 265 | Disable Lighting.EnvironmentDiffuseScale / heavy reflection updates on GRAPHICS: LOW mode for… | pending | |
| 266 | Cap active PointLight / SurfaceLight instances in flight to max 4… | pending | |
| 267 | Use ContentProvider:PreloadAsync() on your core UI PNG icons, shatter starbursts, and… | pending | |
| 268 | Batch multi-panel server break broadcasts in Races into a single per-heartbeat… | pending | |
| 269 | Use table.create() for fixed-size segment, debris, and waypoint arrays in CanyonGenerator.lua… | pending | |
| 270 | Avoid GetDescendants() calls during active flight — index structural panels, cores,… | pending | |
| 271 | Profile MicroProfiler on mobile specifically during a Downtown Core explosion +… | pending | |
| 272 | Cap ViewportFrame camera updates — only spin Garage/Shop 3D previews while… | pending | |
| 273 | Use RunService:BindToRenderStep with explicit Enum.RenderPriority.Camera.Value + 1 for the chase camera… | pending | |
| 274 | Eliminate wait() / spawn() legacy globals everywhere in favor of task.wait(),… | pending | |
| 275 | Run a 20-minute "soak test" (30 consecutive runs without rejoining) monitoring… | pending | |
| 276 | Build a 3-layer adaptive music stem system — Layer 1 (Groove/Bass)… | pending | |
| 277 | Duck background music volume by -4 dB for 0.3s during massive… | pending | |
| 278 | Add subtle Doppler "whoosh-by" SFX when skimming close past tall Downtown… | pending | |
| 279 | Layer impact audio into 2 tracks — a crisp transient crack… | pending | |
| 280 | Randomize pitch (0.92–1.08) on repeated debris/glass hits so smashing 10 panels… | pending | |
| 281 | Add a clean ascending pentatonic chime scale on 1X → 2X… | pending | |
| 282 | Add a subtle downward "power-down" tone when your Chain drops so… | pending | |
| 283 | Add a distinct hydraulic hiss + turbine wind-down SFX when engaging… | pending | |
| 284 | Add a crisp subtle "click-chime" when the 30s Air-Brake capacitor hits… | pending | |
| 285 | Add a celebratory brass/synth stinger when bursting through a Personal Best… | pending | |
| 286 | Add a distinct "Ignition Roar + Clamps Releasing" sound during the… | pending | |
| 287 | Add tactile UI micro-sounds — light mechanical click on tab switch,… | pending | |
| 288 | Add a subtle "Low Hull Alarm" double-chirp (once when crossing below… | pending | |
| 289 | Make the ≤15% Fuel engine sputter unmistakably rhythmic (cough... cough... sputter)… | pending | |
| 290 | Use Roblox SoundGroups (Music, SFX, UI, Ambience) with a master CompressorSoundEffect… | pending | |
| 291 | Add spatial RollOffMinDistance / RollOffMaxDistance on Hub pad launches and Hub… | pending | |
| 292 | Add a subtle crowd-cheer / horn fanfare when triggering Server-Wide 2x… | pending | |
| 293 | Build a clean Haptic Language (HapticService) with distinct motor intensities:… | pending | |
| 294 | Add a HAPTICS: ON/OFF toggle inside the Settings menu for players… | pending | |
| 295 | Play a crisp, satisfying "magnetic zip" SFX when a Fuel or… | pending | |
| 296 | Play a subtle wind-chime / rising whoosh while riding inside a… | pending | |
| 297 | Play a distinct metallic "clang + ricochet ping" whenever your rocket… | pending | |
| 298 | Play a dramatic slow-down "crash boom + settling rubble" sound during… | pending | |
| 299 | Mute/duck flight loops immediately on GuiService.MenuOpened (Roblox Esc menu) so thruster… | pending | |
| 300 | Verify every SoundId in AudioController.lua is owned/licensed and loads cleanly with… | pending | |
| 301 | Make the first 5 seconds of a brand-new player's life magical… | pending | |
| 302 | Run 1 Teaching Stretch choreography:… | pending | |
| 303 | Show a 2-second animated translucent thumb-drag ghost icon over the left… | pending | |
| 304 | Guarantee Run 1 earns enough Rubble to buy Upgrade #1 (≥35… | pending | |
| 305 | Guide the player to their first upgrade cleanly — after Run… | pending | |
| 306 | Keep all UI text strictly concise (3–6 words max per label)… | pending | |
| 307 | Add a LEFT-HANDED CONTROLS toggle in Settings that swaps the Steer… | pending | |
| 308 | Add a COLORBLIND-SAFE palette toggle in Settings — ensures Fuel (lime/orange… | pending | |
| 309 | Add a REDUCE SCREEN SHAKE / FLASHES toggle in Settings (scales… | pending | |
| 310 | Verify full Desktop PC controls (WASD / Arrow keys steering, Space… | pending | |
| 311 | Verify full Gamepad / Console controls (Left Stick steer, RT Throttle,… | pending | |
| 312 | Support iPad / Tablet layouts cleanly — cap maximum button physical… | pending | |
| 313 | Support ultrawide phones & notched screens (ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets on gameplay… | pending | |
| 314 | Verify minimum 4.5:1 text contrast ratio on all buttons, prices, and… | pending | |
| 315 | Add crisp visual icons beside every Settings option (Music, SFX, Haptics,… | pending | |
| 316 | Add a subtle TIP line on the 1-second loading / launch… | pending | |
| 317 | Ensure touching SKIP on Emergency Refuel has a 0.5s anti-accidental-tap guard… | pending | |
| 318 | Make the RUN COMPLETE FLY AGAIN button large, centered-right, and green… | pending | |
| 319 | Show an unmistakable visual arrow on the SHOP button only when… | pending | |
| 320 | Localize number formatting cleanly (1,250, 14.5K, 1.2M) everywhere so high-Condemn scores… | pending | |
| 321 | Add a clean HELP / CONTROLS 1-page visual diagram inside the… | pending | |
| 322 | Ensure brand-new players cannot accidentally trigger Daily Course or 2v2 Race… | pending | |
| 323 | Keep text sizes readable on small 5.5" phones (minimum 14px equivalent… | pending | |
| 324 | Ensure zero English slang or confusing jargon — e.g., label CONDEMN… | pending | |
| 325 | Verify all user-facing strings pass Roblox's Localization Table readiness (AutoLocalize =… | pending | |
| 326 | Enforce server-side Air-Brake capacitor state in RunCore.lua — track airBrakeCharge (0–3.0s),… | pending | |
| 327 | Enforce server-side minimum speed floor (≥55 m/s) so exploiters can't pause… | pending | |
| 328 | Validate every pickup claim against server-known (rocketPos, magnetRadius + tolerance) and… | pending | |
| 329 | Validate every structure/core break claim against the server's deterministic segment table… | pending | |
| 330 | Validate Destruction Chain timestamps strictly on the server (os.clock() - lastHitTime… | pending | |
| 331 | Clamp all incoming client steering/throttle vectors (math.clamp, NaN/Inf rejection via x… | pending | |
| 332 | Rate-limit all economy & social remotes per-player with token buckets (while… | pending | |
| 333 | Sanitize and validate all ProfileStore loads — clamp negative Rubble, NaN… | pending | |
| 334 | Add a clean DataStore version prefix (v1_live_) when flipping Public so… | pending | |
| 335 | Implement graceful BindToClose shutdown that flushes all active player profiles and… | pending | |
| 336 | Wrap all OrderedDataStore, BadgeService, SocialService, and MarketplaceService calls in pcall with… | pending | |
| 337 | Verify TextService:FilterStringAsync on any custom Loadout/Party strings (or restrict Loadout names… | pending | |
| 338 | Add a live ServerHealth telemetry heartbeat logging active player count, average… | pending | |
| 339 | Track a complete First-Run Funnel in AnalyticsService (Joined → StartedRun1 →… | pending | |
| 340 | Track Air-Brake & Fuel telemetry (avgAirBrakeUsagePerRun, overheatCount, runEndReason distribution: target ~45%… | pending | |
| 341 | Track Race adoption telemetry (raceQueueStarts, raceCompletions, botBackfillRate, rematchRate) to measure multiplayer… | pending | |
| 342 | Track Monetization funnel per item (2xThisRun, EmergencyRefuel, StarterPack, ServerFrenzy, 2xPass, Cosmetics)… | pending | |
| 343 | Add a clean in-game VERSION badge (v2.4) in the bottom corner… | pending | |
| 344 | Automate a pre-publish checklist script in CI verifying: zero print() debug… | pending | |
| 345 | Upload both final 16:9 Thumbnails + the 1:1 Icon to Creator… | pending | |
| 346 | Add a short 15–20 second gameplay video trailer (once this final… | pending | |
| 347 | Populate the Roblox Experience Description with scannable emoji bullets + Launch… | pending | |
| 348 | Verify Content Maturity Questionnaire (Ages 9+ / Mild) and Device Compatibility… | pending | |
| 349 | Run a live 4-player stress test in a private server (you… | pending | |
| 350 | Set up a Day-1 / Day-3 / Day-7 Creator Analytics review… | pending | |
