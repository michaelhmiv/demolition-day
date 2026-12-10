--!nonstrict
--[[
	FP5 Slice 11 spec (items 251-275): SegmentPool pre-warm/park/
	BulkMoveTo, quantized buffer intent at 18 Hz, unreliable visual
	telemetry + 15 Hz rival throttling with extrapolation, per-tick
	race break batches, deterministic chunk streaming, fidelity
	guards, 2-beam updrafts, tween destroy-on-complete, Maid audit,
	text caching, cached UI constants, GRAPHICS LOW lighting, the
	4-light cap, asset preload, table.create arrays, flat flight
	indexes, the 12 ms frame budget, legacy wait scan, and soak math.
]]
local fs = require("@lune/fs")
local balance = require("../src/shared/balance")
local CanyonGenerator = require("../src/shared/CanyonGenerator")
local GameCore = require("../src/shared/GameCore")
local MobilePerf = require("../src/shared/MobilePerf")
local ProfileCore = require("../src/server/Data/ProfileCore")

local function T(c, m)
	if not c then
		error(m or "assert failed")
	end
end
local function E(g, w, m)
	if g ~= w then
		error(string.format("%s (got %s want %s)", m or "mismatch", tostring(g), tostring(w)))
	end
end
local function C(text, needle, m)
	T(string.find(text, needle, 1, true) ~= nil, m or ("missing " .. needle))
end
local function NC(text, needle, m)
	T(string.find(text, needle, 1, true) == nil, m or ("must not contain " .. needle))
end
local function S(p)
	return fs.readFile(p)
end
local function countOf(text, needle)
	local n = 0
	local i = 1
	while true do
		local hit = string.find(text, needle, i, true)
		if hit == nil then
			return n
		end
		n += 1
		i = hit + #needle
	end
end

return {
	{
		name = "FP5 251/252/253: SegmentPool pre-warm, parked pool, BulkMoveTo",
		run = function()
			T(MobilePerf.poolPrewarmTotal() >= 150, "pre-warm pool covers the window")
			E(MobilePerf.PARK_Y, -10000, "park depth")
			local park = MobilePerf.parkPosition()
			E(park[1], 0, "park x")
			E(park[3], 0, "park z")
			E(MobilePerf.SEGMENT_POOL_PREWARM.road, 6, "road slabs pre-warmed")
			T(MobilePerf.SEGMENT_POOL_PREWARM.hill > 0, "hill clusters pre-warmed")
			T(MobilePerf.SEGMENT_POOL_PREWARM.pine_canopy > 0, "tree clusters pre-warmed")
			T(MobilePerf.SEGMENT_POOL_PREWARM.skyline > 0, "skyline facades pre-warmed")
			local fb = S("src/server/FieldBuilder.lua")
			C(fb, "function FieldBuilder.prewarmSegmentPool()", "pool pre-warm exported")
			C(fb, "FieldBuilder.prewarmSegmentPool()", "pre-warm called on course creation")
			C(fb, 'Instance.new("Folder")', "stable pool folder created once")
			C(fb, "SegmentPool", "pool folder named")
			C(fb, "Workspace:BulkMoveTo(toPark, parkCFs)", "recycle parks via BulkMoveTo")
			C(fb, "parkedCFrame()", "parked CFrame at -10000")
			NC(fb, "child.Parent = nil", "no Parent=nil pooling left")
			local gs = S("src/server/GameServer.lua")
			C(gs, "FieldBuilder.prewarmSegmentPool()", "pre-warm at client join")
			local fx = S("src/client/EffectsController.lua")
			C(fx, "Workspace:BulkMoveTo(bulkParts, bulkCFs)", "pickup bobbing batched")
			C(fx, "queueBulk", "bulk queue helper")
		end,
	},
	{
		name = "FP5 254: quantized buffer intent at 18 Hz, live GameCore decode",
		run = function()
			E(MobilePerf.INTENT_HZ, 18, "intent cadence")
			E(MobilePerf.INTENT_PACKET_BYTES, 9, "packet bytes")
			local q = MobilePerf.quantizeIntent({
				runId = 42,
				steerX = 0.5,
				steerY = -1,
				throttle = balance.FLIGHT.MAX_THROTTLE,
				airBrake = true,
				lowDebris = true,
				fps = 59.6,
			})
			E(q.steerX, 64, "steer quantized to int8")
			E(q.steerY, -127, "steer extreme clamps")
			E(q.throttle, 255, "throttle max byte")
			E(q.flags, 3, "flags bitfield")
			E(q.fps, 60, "fps byte")
			local d = MobilePerf.decodeIntent(MobilePerf.encodeIntent(q))
			T(d ~= nil, "packet decodes")
			E(d.runId, 42, "runId round-trips")
			T(math.abs(d.steerX - 0.5039) < 0.01, "steer dequantizes close")
			E(d.steerY, -1, "steerY exact at extreme")
			T(d.airBrake and d.lowDebris, "flags round-trip")
			E(d.fps, 60, "fps round-trips")
			T(not MobilePerf.intentChanged(
				q,
				MobilePerf.quantizeIntent({
					runId = 42,
					steerX = 0.504,
					steerY = -1,
					throttle = balance.FLIGHT.MAX_THROTTLE,
					airBrake = true,
					lowDebris = true,
					fps = 12,
				})
			), "sub-quantum jitter is not a delta")
			T(MobilePerf.shouldSendIntent(1.0, 0.9, false) == true, "heartbeat at cadence")
			T(MobilePerf.shouldSendIntent(1.01, 1.0, false) == false, "no spam inside cadence")
			T(MobilePerf.shouldSendIntent(1.051, 1.0, true) == true, "delta flush honoured")
			-- Live buffer intent through the authoritative handler.
			local core = GameCore.create()
			GameCore.addPlayer(core, 7101, "PerfPilot", ProfileCore.defaultData())
			local okStart, _, info =
				GameCore.handleStartRun(core, 7101, { isCotD = false }, 10, "2026-12-08")
			T(okStart and info ~= nil, "run started for buffer intent")
			local buf = MobilePerf.encodeIntent(MobilePerf.quantizeIntent({
				runId = info.runId,
				steerX = 0.25,
				steerY = 0,
				throttle = 1.0,
				airBrake = false,
			}))
			local okBuf = GameCore.handleFlightIntent(core, 7101, buf, 0.05, 10.5)
			T(okBuf, "buffer intent accepted by GameCore")
			local okBad, rBad =
				GameCore.handleFlightIntent(core, 7101, buffer.create(3), 0.05, 10.6)
			T(not okBad and rBad == "wrong_type", "short buffer rejected")
		end,
	},
	{
		name = "FP5 255/256/268: unreliable telemetry, 15 Hz rivals, break batches",
		run = function()
			T(MobilePerf.isUnreliableRemote("FlightIntent"), "intent unreliable")
			T(MobilePerf.isUnreliableRemote("VisualTelemetry"), "telemetry unreliable")
			T(MobilePerf.isUnreliableRemote("SpectateTick"), "spectate unreliable")
			T(not MobilePerf.isUnreliableRemote("FlightTick"), "own flight tick reliable")
			T(not MobilePerf.isUnreliableRemote("SettleRun"), "settle reliable")
			E(MobilePerf.remoteKind("VisualTelemetry"), "unreliable", "kind label")
			T(MobilePerf.rivalBroadcastDue(1.0, 0.9), "rival due after interval")
			T(not MobilePerf.rivalBroadcastDue(1.01, 1.0), "rival not due inside interval")
			-- Extrapolation: target sprinting +x, render gains lead ground.
			local stepped = MobilePerf.rivalRenderStep(
				{ 0, 0, 0 },
				{ 100, 0, 0 },
				{ 90, 0, 0 },
				0.1,
				1 / 60
			)
			T(stepped[1] > 2, "velocity lead pulls render past the stale target")
			T(30 >= stepped[1], "lead stays inside the smooth band")
			local still = MobilePerf.rivalRenderStep(
				{ 0, 0, 0 },
				{ 10, 0, 0 },
				{ 10, 0, 0 },
				0.1,
				1 / 60
			)
			T(still[1] >= 0 and 10 >= still[1], "stationary rival eases in")
			local batch = MobilePerf.makeBreakBatch({ { id = "a" }, { id = "b" }, { id = "c" } })
			E(batch.kind, "RaceBreakBatch", "batch kind")
			E(batch.count, 3, "batch count")
			T(MobilePerf.breakBatchDue(batch.count), "batch due")
			local gs = S("src/server/GameServer.lua")
			C(gs, "UnreliableRemoteEvent", "unreliable remotes wired server-side")
			C(gs, "VisualTelemetry", "visual telemetry remote")
			T(countOf(gs, "queueRaceBreak(") >= 4, "all race claim sites queue into batches")
			C(gs, "flushAllRaceBreaks()", "per-tick batch flush")
			C(gs, "MobilePerf.makeBreakBatch(q)", "single array packet per recipient")
			C(gs, "state.raceRivals = nil", "rival transforms throttled to 15 Hz")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "RaceBreakBatch", "client consumes batched breaks")
			C(cb, "handleRaceClaimBreak(breakEv)", "batch entries reuse claim visuals")
			local fc = S("src/client/FlightController.lua")
			C(fc, "rivalRenderStep", "client extrapolates rivals")
			local proj = S("default.project.json")
			C(proj, '"VisualTelemetry"', "project declares telemetry remote")
			C(proj, '"$className": "UnreliableRemoteEvent"', "project declares unreliable class")
		end,
	},
	{
		name = "FP5 257: deterministic chunk streaming window synced with builder",
		run = function()
			E(MobilePerf.STREAMING_MODE, "custom_deterministic", "custom streaming kept")
			E(MobilePerf.STREAM_LOOKAHEAD_SEGMENTS, 5, "lookahead")
			E(MobilePerf.STREAM_KEEP_BEHIND_SEGMENTS, 2, "keep-behind")
			E(MobilePerf.streamingWindowSegments(), 8, "window segments")
			T(MobilePerf.streamingWithinBudget(220), "window RAM estimate inside 600 MB")
			T(MobilePerf.estimateStreamingWindowMb(220) < 600, "estimate numeric")
			local rc = S("src/shared/RunCore.lua")
			C(rc, "MobilePerf.STREAM_LOOKAHEAD_SEGMENTS", "runner streams on the shared window")
			local fb = S("src/server/FieldBuilder.lua")
			C(fb, "despawnPassedSegments", "builder despawns passed segments")
			C(fb, "recycleExteriorFolder", "despawn recycles into the pool")
		end,
	},
	{
		name = "FP5 258/259: fidelity guards for decorative and distant parts",
		run = function()
			E(MobilePerf.DECORATIVE_COLLISION_FIDELITY, "Box", "decorative Box")
			E(MobilePerf.COMPLEX_ROCKET_COLLISION_FIDELITY, "Hull", "rocket Hull")
			E(MobilePerf.DISTANT_RENDER_FIDELITY, "Performance", "distant Performance")
			T(MobilePerf.isDistantPoolKey("pine_canopy"), "far trees distant")
			T(MobilePerf.isDistantPoolKey("skyline"), "skyline distant")
			T(not MobilePerf.isDistantPoolKey("road"), "road slab not distant-keyed")
			local fb = S("src/server/FieldBuilder.lua")
			C(fb, "Enum.CollisionFidelity.Box", "scenery Box guard")
			C(fb, "Enum.RenderFidelity.Performance", "distant Performance guard")
			local rv = S("src/client/RocketVisuals.lua")
			C(rv, "Enum.CollisionFidelity.Hull", "rocket Hull guard")
			C(rv, "Enum.CollisionFidelity.Box", "rocket decor Box guard")
		end,
	},
	{
		name = "FP5 260: updrafts are a 2-segment beam helix with no alpha column",
		run = function()
			local fb = S("src/server/FieldBuilder.lua")
			NC(fb, "UpdraftInnerColumn", "stacked alpha column removed")
			C(fb, "for h = 1, 2 do", "exactly two helix beams")
			C(fb, "WindRibbon_", "helix ribbons remain")
			C(fb, "TextureSpeed = 2.4", "scrolling texture speed kept")
		end,
	},
	{
		name = "FP5 261/262: tweens destroy on complete, Maid audits connections",
		run = function()
			for _, path in { "src/client/EffectsController.lua", "src/client/ui/RunHudSurface.lua" } do
				local text = S(path)
				C(text, "local function createTween(", "tween helper in " .. path)
				C(text, "tween:Destroy()", "destroy on complete in " .. path)
				E(
					countOf(text, "TweenService:Create("),
					1,
					"only the helper creates tweens in " .. path
				)
			end
			local maid = MobilePerf.newMaid()
			local disconnected = 0
			local conn = {
				Disconnect = function()
					disconnected += 1
				end,
			}
			MobilePerf.maidGiveTask(maid, conn)
			local ran = false
			MobilePerf.maidGiveTask(maid, function()
				ran = true
			end)
			E(MobilePerf.maidCount(maid), 2, "maid tracks both tasks")
			MobilePerf.maidDestroy(maid)
			E(disconnected, 1, "connection disconnected by maid")
			T(ran, "function task ran on destroy")
			E(MobilePerf.maidCount(maid), 0, "maid empty after destroy")
			MobilePerf.maidDestroy(maid)
			local fc = S("src/client/FlightController.lua")
			C(fc, "BindToRenderStep", "chase camera bound to render step")
			C(fc, "Enum.RenderPriority.Camera.Value + 1", "camera priority + 1 (item 273)")
			C(fc, "maidGiveTask(lifecycleMaid", "lifetime connections maid-tracked")
			C(fc, "function FlightController.cleanupRunConnections()", "run-end maid cleanup")
			C(fc, "function FlightController.getConnectionAudit()", "connection audit exposed")
		end,
	},
	{
		name = "FP5 263/264/272: text cache, cached colors, viewport gating",
		run = function()
			local cache = MobilePerf.newTextCache()
			T(MobilePerf.setCachedText(cache, "fuel", "42%"), "first write paints")
			T(not MobilePerf.setCachedText(cache, "fuel", "42%"), "same rounded value skipped")
			T(MobilePerf.setCachedText(cache, "fuel", "43%"), "changed value paints")
			T(not MobilePerf.viewportSpinActive(false), "hidden viewport does not spin")
			T(MobilePerf.viewportSpinActive(true), "visible viewport spins")
			local hud = S("src/client/ui/RunHudSurface.lua")
			T(countOf(hud, "setCachedText(textCache") >= 6, "HUD meters write only on change")
			C(hud, "local CROSS_WHITE = Color3.fromRGB(255, 255, 255)", "white cached at load")
			C(hud, "local crossCol = CROSS_WHITE", "crosshair uses cached color")
			C(hud, "local PB_GLOW_BG = Color3.fromRGB(122, 94, 18)", "glow bg cached at load")
			local shop = S("src/client/ui/ShopSurface.lua")
			C(shop, "viewportSpinActive(root.Visible)", "garage spin gated on visibility")
			local hub = S("src/client/ui/HubSurface.lua")
			C(hub, "viewportSpinActive(drawerBackdrop.Visible)", "shop previews gated on drawer")
		end,
	},
	{
		name = "FP5 265/266: GRAPHICS LOW lighting scales and the 4-light cap",
		run = function()
			local lowCfg = MobilePerf.lowGraphicsLighting(true)
			E(lowCfg.environmentDiffuseScale, 0, "low kills diffuse reflections")
			E(lowCfg.environmentSpecularScale, 0, "low kills specular")
			E(lowCfg.globalShadows, false, "low kills shadows")
			local highCfg = MobilePerf.lowGraphicsLighting(false)
			E(highCfg.environmentDiffuseScale, 1, "high restores diffuse")
			local fx = S("src/client/EffectsController.lua")
			C(fx, "Lighting.EnvironmentDiffuseScale", "low mode applied to Lighting")
			C(fx, "lowGraphicsLighting(low)", "effects read the shared LOW table")
			local plan =
				MobilePerf.lightPlan({ thruster = true, aura = true, explosions = 5, orbs = 3 })
			T(4 >= plan.total, "plan never exceeds 4 lights")
			T(plan.thruster, "thruster keeps priority")
			T(plan.explosions >= 1, "nearest explosion keeps a light")
			local fb = S("src/server/FieldBuilder.lua")
			C(fb, "orbLightCount", "orb glow lights counted and capped")
			local rv = S("src/client/RocketVisuals.lua")
			C(rv, "MAX_FLIGHT_LIGHTS", "rig cites the shared light budget")
		end,
	},
	{
		name = "FP5 267/269/270: preload, table.create arrays, flat flight indexes",
		run = function()
			local ids = MobilePerf.dedupeAssetIds({ "a.wav", "b.wav", "a.wav", "", "c.wav" })
			E(#ids, 3, "asset ids deduped")
			local cb = S("src/client/ClientBootstrap.client.lua")
			C(cb, "ContentProvider:PreloadAsync(unique)", "SFX preloaded at load")
			C(cb, "dedupeAssetIds(ids)", "preload list deduped")
			local cg = S("src/shared/CanyonGenerator.lua")
			T(countOf(cg, "table.create(") >= 6, "generator arrays pre-sized")
			local rc = S("src/shared/RunCore.lua")
			T(countOf(rc, "table.create(") >= 6, "run arrays pre-sized")
			local gc = S("src/shared/GameCore.lua")
			C(gc, "table.create(600)", "ghost waypoint array pre-sized")
			local fc = S("src/client/FlightController.lua")
			NC(fc, "activeFolder:GetDescendants()", "no whole-course scan per frame")
			C(fc, "lensDebrisParts", "flat lens debris index")
			local fx = S("src/client/EffectsController.lua")
			NC(fx, "child:GetDescendants()", "moving props scan direct children")
			NC(fx, "gate:GetDescendants()", "gate shatter scans direct children")
		end,
	},
	{
		name = "FP5 271/274/275: frame budget, no legacy wait/spawn, soak verdict",
		run = function()
			E(MobilePerf.FRAME_BUDGET_MS, 12, "12 ms frame budget")
			T(MobilePerf.frameWithinBudget(11.5), "11.5 ms inside budget")
			T(MobilePerf.frameWithinBudget(12), "12 ms at budget")
			T(not MobilePerf.frameWithinBudget(12.5), "12.5 ms over budget")
			T(not MobilePerf.frameWithinBudget(0 / 0), "NaN frame time fails budget")
			E(MobilePerf.worstCaseFrameMs(4, 6), 10, "spawn plus explosion sums")
			-- Headless proxy for the worst-case profile: generating a deep
			-- Downtown segment must stay far inside one frame budget.
			local t0 = os.clock()
			for i = 1, 20 do
				local plan = CanyonGenerator.generateSegment(777, 90 + i, false, false)
				T(plan ~= nil and #plan.parts > 0, "segment generated")
			end
			local avgMs = (os.clock() - t0) * 1000 / 20
			T(MobilePerf.frameWithinBudget(avgMs), "segment gen inside budget headlessly")
			-- Legacy globals scan over the whole src tree (item 274).
			local scanned = 0
			local legacy = { "[^%w_.]wait%(", "[^%w_.]spawn%(", "[^%w_.]delay%(" }
			local function scanDir(dir)
				for _, entry in fs.readDir(dir) do
					local entryName = entry
					if type(entry) == "table" then
						entryName = entry.name
					end
					local full = dir .. "/" .. tostring(entryName)
					local dirOk = pcall(function()
						return fs.readDir(full)
					end)
					if dirOk then
						scanDir(full)
					elseif string.sub(tostring(entryName), -4) == ".lua" then
						local content = fs.readFile(full)
						scanned += 1
						for _, pattern in legacy do
							local hit = string.find(content, pattern)
							T(
								hit == nil,
								"legacy global "
									.. pattern
									.. " in "
									.. full
									.. " at "
									.. tostring(hit)
							)
						end
					end
				end
			end
			scanDir("src")
			T(scanned >= 40, "legacy scan covered the tree")
			-- Soak verdict math (item 275): flat passes, leaking fails.
			E(MobilePerf.SOAK_RUNS, 30, "30 soak runs")
			E(MobilePerf.SOAK_MINUTES, 20, "20 minute soak")
			local flatTracker = MobilePerf.newSoakTracker()
			for i = 1, 30 do
				MobilePerf.recordSoakSample(flatTracker, i, 400 + (i % 3))
			end
			local flatVerdict = MobilePerf.soakVerdict(flatTracker)
			T(flatVerdict.ok and flatVerdict.flat, "flat soak passes")
			local leakTracker = MobilePerf.newSoakTracker()
			for i = 1, 30 do
				MobilePerf.recordSoakSample(leakTracker, i, 400 + i * 3)
			end
			local leakVerdict = MobilePerf.soakVerdict(leakTracker)
			T(not leakVerdict.ok and not leakVerdict.flat, "leaking soak fails")
		end,
	},
}
