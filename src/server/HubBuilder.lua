--!strict
--[[
	HubBuilder — 3D Social Hub Launch Complex (v2.3 base + FP4 Section 5
	rows 126-160: podium avatars/trophies + spotlight, hovering Server King
	crown + CONDEMN badges, bright textured tarmac, separated sign zones,
	four populated pedestals under a bold banner, west launch-pad row with
	gantry frames and holographic rockets, CotD truss archway, race-pad
	slot grid + spinning hologram, jumbotron slide cycle + coop light-bar,
	garage hangar, canyon overlook, daily chest, codes terminal, perimeter
	fence, ambient props, spawn facing the podium, takeoff events).

	Placement lives in shared/HubLayout so Lune specs assert the layout;
	this module only instantiates parts. Zero AlwaysOnTop BillboardGuis in
	the hub; signs are physical SurfaceGuis with strict MaxDistance.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FieldBuilder = require(script.Parent.FieldBuilder)
local HubLayout = require(game:GetService("ReplicatedStorage").Shared.HubLayout)
local TrackSystem = require(game:GetService("ReplicatedStorage").Shared.TrackSystem)

local HubBuilder = {}

local hubBuilt = false
local racePadBorderRef: BasePart? = nil
local racePadSignRef: TextLabel? = nil
local cotdArchBodyRef: TextLabel? = nil
local raceHologramRef: BasePart? = nil
local raceSlotRefs: { BasePart } = {}
local jumboLightBarRefs: { BasePart } = {}
local dailyExclaimRefs: { BasePart } = {}
local dailyChestReadyAny = false
local jumbotronCycleIdx = 0
local lastJumbotronCycleAt = 0
local coopTowerRefs: { BasePart } = {}
local coopTowerBodyRef: TextLabel? = nil
local tickerLabelRef: TextLabel? = nil
local tickerTextWidthStuds = 60
local blimpBannerBodyRef: TextLabel? = nil
local blimpModelRef: Model? = nil
local blimpBaseCF: CFrame? = nil
local condemnPlungerRef: Model? = nil
local condemnPlungerBaseCF: CFrame? = nil
local seasonalBannerRefs: { BasePart } = {}
local seasonalBuntingRefs: { BasePart } = {}
local dummyBoopClock = -100
local throneSignRef: TextLabel? = nil
local dummyPivotBaseCF: CFrame? = nil

export type PodiumEntry = {
	userId: number,
	name: string,
	bestDistance: number,
	bestScore: number,
	cotdDistance: number,
	racesWon: number,
	weeklyRaceWins: number?,
	raceRating: number?,
	trackLevels: { [string]: number }?,
	equippedSkin: string?,
	condemnLevel: number?,
}

local function makeHubPart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	parent: Instance,
	canCollide: boolean?,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = if canCollide ~= nil then canCollide else true
	if canCollide == true then
		p.CanQuery = true
	else
		p.CanQuery = false
		p.CanTouch = false
	end
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeSurfaceBoard(
	part: BasePart,
	face: Enum.NormalId,
	titleText: string,
	bodyText: string,
	accentColor: Color3,
	maxDist: number?
): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Name = "BoardGui_" .. face.Name
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.MaxDistance = maxDist or 85
	sg.Parent = part

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(16, 24, 42)
	bg.BorderSizePixel = 0
	bg.Parent = sg

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = bg

	local head = Instance.new("TextLabel")
	head.Name = "Header"
	head.Size = UDim2.fromScale(1, 0.26)
	head.BackgroundTransparency = 1
	head.Font = Enum.Font.FredokaOne
	head.Text = titleText
	head.TextColor3 = accentColor
	head.TextScaled = true
	local headConstraint = Instance.new("UITextSizeConstraint")
	headConstraint.MinTextSize = 10
	headConstraint.MaxTextSize = 90
	headConstraint.Parent = head
	head.Parent = bg

	local body = Instance.new("TextLabel")
	body.Name = "Body"
	body.Size = UDim2.fromScale(1, 0.70)
	body.Position = UDim2.fromScale(0, 0.28)
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.GothamBold
	body.Text = bodyText
	body.TextColor3 = Color3.fromRGB(242, 246, 255)
	body.TextScaled = true
	local bodyConstraint = Instance.new("UITextSizeConstraint")
	bodyConstraint.MinTextSize = 10
	bodyConstraint.MaxTextSize = 90
	bodyConstraint.Parent = body
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Parent = bg

	return body
end

local function applyDaytimeHubLighting()
	-- FP5 item 158: warm golden-hour hub light (long crisp gantry
	-- shadows, soft sun rays over the canyon overlook).
	local cfg = HubLayout.HUB_SUNSET_LIGHTING
	Lighting.ClockTime = cfg.clockTime
	Lighting.Brightness = cfg.brightness
	Lighting.Ambient = Color3.fromRGB(cfg.ambientRgb[1], cfg.ambientRgb[2], cfg.ambientRgb[3])
	Lighting.OutdoorAmbient =
		Color3.fromRGB(cfg.outdoorRgb[1], cfg.outdoorRgb[2], cfg.outdoorRgb[3])
	Lighting.FogEnd = cfg.fogEnd
	Lighting.GlobalShadows = true

	local atm = Lighting:FindFirstChild("CanyonAtmosphere")
	if atm == nil then
		local newAtm = Instance.new("Atmosphere")
		newAtm.Name = "CanyonAtmosphere"
		newAtm.Density = 0.24
		newAtm.Offset = 0.22
		newAtm.Color = Color3.fromRGB(232, 196, 168)
		newAtm.Decay = Color3.fromRGB(178, 138, 116)
		newAtm.Glare = cfg.atmosphereGlare
		newAtm.Haze = cfg.atmosphereHaze
		newAtm.Parent = Lighting
	elseif atm:IsA("Atmosphere") then
		atm.Glare = cfg.atmosphereGlare
		atm.Haze = cfg.atmosphereHaze
	end
	if Lighting:FindFirstChildOfClass("Sky") == nil then
		local sky = Instance.new("Sky")
		sky.Name = "HubSky"
		sky.CelestialBodiesShown = true
		sky.SunAngularSize = 20
		sky.Parent = Lighting
	end
	local rays = Lighting:FindFirstChild("HubSunRays")
	if rays == nil then
		local newRays = Instance.new("SunRaysEffect")
		newRays.Name = "HubSunRays"
		newRays.Intensity = cfg.sunRaysIntensity
		newRays.Spread = 0.7
		newRays.Parent = Lighting
	end
end

local function buildPedestalCosmeticModel(parent: Instance, baseCF: CFrame, index: number)
	local def = HubLayout.pedestalDef(index)
	local model = Instance.new("Model")
	model.Name = "CosmeticPreview_" .. tostring(index)
	model.Parent = parent

	if def.modelKind == "hazard_rocket" then
		local body = makeHubPart(
			"Body",
			Vector3.new(1.3, 3.2, 1.3),
			baseCF * CFrame.new(0, 2.0, 0),
			Color3.fromRGB(245, 196, 24),
			Enum.Material.SmoothPlastic,
			model,
			false
		)
		makeHubPart(
			"Stripe1",
			Vector3.new(1.38, 0.55, 1.38),
			baseCF * CFrame.new(0, 2.4, 0),
			Color3.fromRGB(28, 30, 36),
			Enum.Material.SmoothPlastic,
			model,
			false
		)
		makeHubPart(
			"Stripe2",
			Vector3.new(1.38, 0.55, 1.38),
			baseCF * CFrame.new(0, 1.3, 0),
			Color3.fromRGB(28, 30, 36),
			Enum.Material.SmoothPlastic,
			model,
			false
		)
		makeHubPart(
			"Nose",
			Vector3.new(1.0, 1.1, 1.0),
			baseCF * CFrame.new(0, 4.0, 0),
			Color3.fromRGB(232, 54, 44),
			Enum.Material.Metal,
			model,
			false
		)
		model.PrimaryPart = body
	elseif def.modelKind == "chrome_rocket" then
		local body = makeHubPart(
			"Body",
			Vector3.new(1.35, 3.2, 1.35),
			baseCF * CFrame.new(0, 2.0, 0),
			Color3.fromRGB(214, 224, 236),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"Nose",
			Vector3.new(0.95, 1.05, 0.95),
			baseCF * CFrame.new(0, 3.95, 0),
			Color3.fromRGB(52, 64, 84),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"FinL",
			Vector3.new(0.22, 1.3, 1.4),
			baseCF * CFrame.new(-0.85, 1.1, 0),
			Color3.fromRGB(56, 120, 180),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"FinR",
			Vector3.new(0.22, 1.3, 1.4),
			baseCF * CFrame.new(0.85, 1.1, 0),
			Color3.fromRGB(56, 120, 180),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"Collar",
			Vector3.new(1.52, 0.4, 1.52),
			baseCF * CFrame.new(0, 2.9, 0),
			Color3.fromRGB(56, 208, 255),
			Enum.Material.Neon,
			model,
			false
		)
		model.PrimaryPart = body
	elseif def.modelKind == "gold_rocket" then
		local body = makeHubPart(
			"Body",
			Vector3.new(1.4, 3.4, 1.4),
			baseCF * CFrame.new(0, 2.1, 0),
			Color3.fromRGB(252, 206, 44),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"FinL",
			Vector3.new(0.25, 1.5, 1.3),
			baseCF * CFrame.new(-0.95, 1.2, 0),
			Color3.fromRGB(214, 158, 24),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"FinR",
			Vector3.new(0.25, 1.5, 1.3),
			baseCF * CFrame.new(0.95, 1.2, 0),
			Color3.fromRGB(214, 158, 24),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"Nose",
			Vector3.new(1.0, 1.15, 1.0),
			baseCF * CFrame.new(0, 4.25, 0),
			Color3.fromRGB(249, 115, 22),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"Collar",
			Vector3.new(1.58, 0.42, 1.58),
			baseCF * CFrame.new(0, 3.0, 0),
			Color3.fromRGB(255, 236, 150),
			Enum.Material.Neon,
			model,
			false
		)
		model.PrimaryPart = body
	else
		local orb = makeHubPart(
			"FlameCore",
			Vector3.new(2.0, 2.0, 2.0),
			baseCF * CFrame.new(0, 2.2, 0),
			Color3.fromRGB(255, 128, 24),
			Enum.Material.Neon,
			model,
			false
		)
		orb.Shape = Enum.PartType.Ball
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 120)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 112, 24)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 32, 16)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.7),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		pe.Lifetime = NumberRange.new(0.4, 0.8)
		pe.Rate = 18
		pe.Speed = NumberRange.new(3, 6)
		pe.Parent = orb
		model.PrimaryPart = orb
	end
end

-- Row 136: empty pads still gleam with a holographic starter rocket so the
-- hub reads as a launch base even in a fresh 1-player server. A real
-- session rocket (GameServer.refreshHubRocketPad) replaces it on join.
local function buildHoloPadRocket(pad: BasePart)
	if pad:FindFirstChild("RocketDisplay") ~= nil then
		return
	end
	if pad:FindFirstChild("HoloRocketDisplay") ~= nil then
		return
	end
	local model = FieldBuilder.buildRocketMorphModel(
		pad,
		pad.CFrame * CFrame.new(0, 0.5, 0),
		TrackSystem.defaultLevels(),
		"",
		0
	)
	model.Name = "HoloRocketDisplay"
	model:SetAttribute("IsHoloRocket", true)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Transparency = 0.45
		end
	end
end

function HubBuilder.ensureSocialHub(
	onPromptCotD: (Player) -> (),
	onPromptRacePad: (Player) -> (),
	onPromptPedestal: (Player, number) -> (),
	onPromptLaunchPad: ((Player) -> ())?,
	onPromptGarage: ((Player) -> ())?,
	onPromptCodes: ((Player) -> ())?,
	onPromptDailyChest: ((Player) -> ())?,
	onPromptInspectPad: ((Player, number) -> ())?,
	onPromptDummy: ((Player) -> ())?,
	onPromptContracts: ((Player) -> ())?
)
	if hubBuilt then
		return
	end
	local hub = Workspace:FindFirstChild("Hub")
	if hub == nil then
		return
	end
	hubBuilt = true

	applyDaytimeHubLighting()

	for _, desc in hub:GetDescendants() do
		if desc:IsA("BillboardGui") then
			desc:Destroy()
		end
	end

	-- Row 130: blank legacy template slabs (untextured walls/slabs from the
	-- old hub layout) never stack behind the authored signs.
	for _, slabName in
		{
			"LeaderboardWall",
			"CotDBoardWall",
			"CotDBoardBase",
			"UpgradeStationBase",
			"UpgradeStationKiosk",
			"SpectateOverlook",
		}
	do
		local slab = hub:FindFirstChild(slabName)
		if slab ~= nil then
			slab:Destroy()
		end
	end

	-- Row 129: bright sunlit concrete tarmac (the template part is HubFloor).
	local deck = hub:FindFirstChild("HubDeck")
	if deck == nil then
		deck = hub:FindFirstChild("HubFloor")
	end
	if deck ~= nil and deck:IsA("BasePart") then
		deck.Color = Color3.fromRGB(178, 184, 192)
		deck.Material = Enum.Material.Concrete
	end

	-- Row 155: spawn faces the podium due north (Identity front is -Z).
	local spawnLoc = hub:FindFirstChild("SpawnLocation")
	if spawnLoc ~= nil and spawnLoc:IsA("BasePart") then
		local ring1 = HubLayout.spawnRingPoint(1)
		local spawnY = (spawnLoc :: BasePart).Position.Y
		-- Every ring point faces due north (-Z): Podium & Overlook.
		spawnLoc.CFrame = CFrame.lookAt(
			Vector3.new(ring1.x, spawnY, ring1.z),
			Vector3.new(ring1.x, spawnY, ring1.z - 10)
		)
		spawnLoc:SetAttribute("FacingPodium", true)
		spawnLoc:SetAttribute("SpawnRingIndex", 1)
		for ringIdx = 2, HubLayout.SPAWN_RING_COUNT do
			local rp = HubLayout.spawnRingPoint(ringIdx)
			local extraSpawn = Instance.new("SpawnLocation")
			extraSpawn.Name = "SpawnLocation_Ring" .. tostring(ringIdx)
			extraSpawn.Size = Vector3.new(6, 1, 6)
			extraSpawn.CFrame =
				CFrame.lookAt(Vector3.new(rp.x, spawnY, rp.z), Vector3.new(rp.x, spawnY, rp.z - 10))
			extraSpawn.Transparency = 0.7
			extraSpawn:SetAttribute("SpawnRingIndex", ringIdx)
			extraSpawn:SetAttribute("FacingPodium", true)
			extraSpawn.Parent = hub
		end
	end

	local propsFolder = Instance.new("Folder")
	propsFolder.Name = "HubPropsAndArchitecture"
	propsFolder.Parent = hub
	for ringIdx = 1, HubLayout.SPAWN_RING_COUNT do
		local rp = HubLayout.spawnRingPoint(ringIdx)
		local marker = makeHubPart(
			"SpawnRingMarker_" .. tostring(ringIdx),
			Vector3.new(5.4, 0.12, 5.4),
			CFrame.new(rp.x, 0.08, rp.z),
			Color3.fromRGB(56, 208, 255),
			Enum.Material.Neon,
			propsFolder,
			false,
			0.45
		)
		marker.Shape = Enum.PartType.Cylinder
	end

	-- Row 129: grass apron under the tarmac, perimeter curbs, painted
	-- yellow safety border, spawn crossing stripes, and tire skid marks.
	makeHubPart(
		"GrassApron",
		Vector3.new(280, 1, 220),
		CFrame.new(0, -1.7, 10),
		Color3.fromRGB(92, 158, 86),
		Enum.Material.Grass,
		propsFolder,
		false
	)
	makeHubPart(
		"CurbN",
		Vector3.new(182, 0.5, 1.6),
		CFrame.new(0, 0.1, -54.2),
		Color3.fromRGB(150, 156, 164),
		Enum.Material.Concrete,
		propsFolder,
		false
	)
	makeHubPart(
		"CurbS",
		Vector3.new(182, 0.5, 1.6),
		CFrame.new(0, 0.1, 74.2),
		Color3.fromRGB(150, 156, 164),
		Enum.Material.Concrete,
		propsFolder,
		false
	)
	makeHubPart(
		"CurbW",
		Vector3.new(1.6, 0.5, 130),
		CFrame.new(-89.2, 0.1, 10),
		Color3.fromRGB(150, 156, 164),
		Enum.Material.Concrete,
		propsFolder,
		false
	)
	makeHubPart(
		"CurbE",
		Vector3.new(1.6, 0.5, 130),
		CFrame.new(89.2, 0.1, 10),
		Color3.fromRGB(150, 156, 164),
		Enum.Material.Concrete,
		propsFolder,
		false
	)
	local safetyCol = Color3.fromRGB(246, 196, 24)
	makeHubPart(
		"SafetyLineN",
		Vector3.new(168, 0.1, 0.9),
		CFrame.new(0, 0.06, -49),
		safetyCol,
		Enum.Material.SmoothPlastic,
		propsFolder,
		false
	)
	makeHubPart(
		"SafetyLineS",
		Vector3.new(168, 0.1, 0.9),
		CFrame.new(0, 0.06, 69),
		safetyCol,
		Enum.Material.SmoothPlastic,
		propsFolder,
		false
	)
	makeHubPart(
		"SafetyLineW",
		Vector3.new(0.9, 0.1, 118),
		CFrame.new(-84, 0.06, 10),
		safetyCol,
		Enum.Material.SmoothPlastic,
		propsFolder,
		false
	)
	makeHubPart(
		"SafetyLineE",
		Vector3.new(0.9, 0.1, 118),
		CFrame.new(84, 0.06, 10),
		safetyCol,
		Enum.Material.SmoothPlastic,
		propsFolder,
		false
	)
	for stripe = 1, 5 do
		makeHubPart(
			"CrossingStripe_" .. tostring(stripe),
			Vector3.new(1.1, 0.1, 7),
			CFrame.new(-4.4 + (stripe - 1) * 2.2, 0.06, 33),
			Color3.fromRGB(240, 244, 248),
			Enum.Material.SmoothPlastic,
			propsFolder,
			false
		)
	end
	for sk = 1, 10 do
		local t = (sk - 1) / 9
		local sx = -22 - 26 * t
		local sz = 16 + 13 * math.sin(t * 1.3)
		makeHubPart(
			"SkidMark_" .. tostring(sk),
			Vector3.new(3.4, 0.09, 0.9),
			CFrame.new(sx, 0.05, sz) * CFrame.Angles(0, -0.45 + t * 0.5, 0),
			Color3.fromRGB(38, 40, 46),
			Enum.Material.Asphalt,
			propsFolder,
			false
		)
	end

	-- Row 146: glowing dashed floor guide-lines from spawn to each district.
	local guideColors: { [string]: Color3 } = {
		gold = Color3.fromRGB(252, 206, 44),
		cyan = Color3.fromRGB(56, 189, 248),
		red = Color3.fromRGB(240, 92, 88),
		orange = Color3.fromRGB(249, 157, 28),
	}
	for _, route in HubLayout.GUIDE_ROUTES do
		local col = guideColors[route.colorKind] or guideColors.gold
		for _, seg in HubLayout.guideDashSegments(route) do
			makeHubPart(
				"GuideDash_" .. route.id,
				Vector3.new(math.max(0.6, seg.length), 0.09, 1.15),
				CFrame.new(seg.x, 0.1, seg.z) * CFrame.Angles(0, seg.yawRad, 0),
				col,
				Enum.Material.Neon,
				propsFolder,
				false
			)
		end
	end

	-- FP5 item 165: crisp asphalt roads with concrete curbs + painted
	-- crosswalks from spawn to every district (under the guide dashes).
	for _, road in HubLayout.ROADS do
		makeHubPart(
			"AsphaltRoad_" .. road.id,
			Vector3.new(road.w, 0.08, road.d),
			CFrame.new(road.x, 0.02, road.z),
			Color3.fromRGB(54, 56, 64),
			Enum.Material.Asphalt,
			propsFolder,
			false
		)
		if road.w >= road.d then
			makeHubPart(
				"RoadCurb_" .. road.id .. "N",
				Vector3.new(road.w, 0.24, 0.7),
				CFrame.new(road.x, 0.12, road.z - road.d * 0.5 - 0.35),
				Color3.fromRGB(168, 172, 180),
				Enum.Material.Concrete,
				propsFolder,
				false
			)
			makeHubPart(
				"RoadCurb_" .. road.id .. "S",
				Vector3.new(road.w, 0.24, 0.7),
				CFrame.new(road.x, 0.12, road.z + road.d * 0.5 + 0.35),
				Color3.fromRGB(168, 172, 180),
				Enum.Material.Concrete,
				propsFolder,
				false
			)
		else
			makeHubPart(
				"RoadCurb_" .. road.id .. "W",
				Vector3.new(0.7, 0.24, road.d),
				CFrame.new(road.x - road.w * 0.5 - 0.35, 0.12, road.z),
				Color3.fromRGB(168, 172, 180),
				Enum.Material.Concrete,
				propsFolder,
				false
			)
			makeHubPart(
				"RoadCurb_" .. road.id .. "E",
				Vector3.new(0.7, 0.24, road.d),
				CFrame.new(road.x + road.w * 0.5 + 0.35, 0.12, road.z),
				Color3.fromRGB(168, 172, 180),
				Enum.Material.Concrete,
				propsFolder,
				false
			)
		end
	end
	for cwIdx, cw in HubLayout.crosswalkPositions() do
		for stripe = 1, 5 do
			local off = (stripe - 3) * 1.6
			if cw.yawRad == 0 then
				makeHubPart(
					"Crosswalk_" .. tostring(cwIdx) .. "_" .. tostring(stripe),
					Vector3.new(7, 0.09, 0.9),
					CFrame.new(cw.x, 0.07, cw.z + off),
					Color3.fromRGB(240, 244, 248),
					Enum.Material.SmoothPlastic,
					propsFolder,
					false
				)
			else
				makeHubPart(
					"Crosswalk_" .. tostring(cwIdx) .. "_" .. tostring(stripe),
					Vector3.new(0.9, 0.09, 7),
					CFrame.new(cw.x + off, 0.07, cw.z),
					Color3.fromRGB(240, 244, 248),
					Enum.Material.SmoothPlastic,
					propsFolder,
					false
				)
			end
		end
	end

	-- FP5 item 166: glowing Session-1 chevron arrows (client toggles
	-- visibility per profile stage via the ChevronStage attribute).
	for _, route in HubLayout.CHEVRON_ROUTES do
		local chevCol = if route.id == "toLaunch"
			then Color3.fromRGB(252, 212, 44)
			else Color3.fromRGB(56, 208, 255)
		for ci, pos in HubLayout.chevronPositions(route.id) do
			for sideIdx, sign in { -1, 1 } do
				local bar = makeHubPart(
					"SessionChevron_" .. route.id .. "_" .. tostring(ci) .. "_" .. tostring(sideIdx),
					Vector3.new(3.4, 0.12, 0.9),
					CFrame.new(pos.x, 0.15, pos.z)
						* CFrame.Angles(0, pos.yawRad + sign * math.rad(38), 0),
					chevCol,
					Enum.Material.Neon,
					propsFolder,
					false
				)
				bar:SetAttribute("ChevronStage", route.id)
			end
		end
	end

	-- Rows 136/137: west launch-pad row (PAD 01-10) with yellow gantry
	-- frames, numbered blast decals, prompts, and holographic rockets.
	local pads = hub:FindFirstChild("RocketPads")
	if pads ~= nil then
		for i = 1, HubLayout.PAD_COUNT do
			local pad = pads:FindFirstChild("Pad_" .. tostring(i))
			local pos = HubLayout.padPosition(i)
			if pad ~= nil and pad:IsA("BasePart") then
				pad.CFrame = CFrame.new(pos.x, 0.4, pos.z)
				pad.Size = Vector3.new(HubLayout.PAD_SIZE_STUDS, 0.8, HubLayout.PAD_SIZE_STUDS)
				pad.Color = Color3.fromRGB(122, 128, 138)
				pad.Material = Enum.Material.Concrete
				makeHubPart(
					"HazardTrim_" .. tostring(i),
					Vector3.new(8.4, 0.28, 8.4),
					pad.CFrame * CFrame.new(0, -0.22, 0),
					Color3.fromRGB(246, 196, 24),
					Enum.Material.SmoothPlastic,
					propsFolder,
					false
				)
				local gantryCol = Color3.fromRGB(224, 178, 32)
				makeHubPart(
					"GantryPostL_" .. tostring(i),
					Vector3.new(0.9, 11, 0.9),
					CFrame.new(pos.x - 4.6, 5.5, pos.z - 3.6),
					gantryCol,
					Enum.Material.Metal,
					propsFolder,
					true
				)
				makeHubPart(
					"GantryPostR_" .. tostring(i),
					Vector3.new(0.9, 11, 0.9),
					CFrame.new(pos.x - 4.6, 5.5, pos.z + 3.6),
					gantryCol,
					Enum.Material.Metal,
					propsFolder,
					true
				)
				makeHubPart(
					"GantryBar_" .. tostring(i),
					Vector3.new(0.9, 0.9, 8.1),
					CFrame.new(pos.x - 4.6, 10.8, pos.z),
					gantryCol,
					Enum.Material.Metal,
					propsFolder,
					false
				)
				local sg = Instance.new("SurfaceGui")
				sg.Name = "PadTarmacSign"
				sg.Face = Enum.NormalId.Top
				sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				sg.PixelsPerStud = 20
				sg.MaxDistance = 65
				sg.Parent = pad
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(1, 0.42)
				lbl.Position = UDim2.fromScale(0, 0.30)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.FredokaOne
				lbl.Text = HubLayout.padLabel(i)
				lbl.TextColor3 = Color3.fromRGB(252, 212, 44)
				lbl.TextScaled = true
				lbl.Parent = sg
				buildHoloPadRocket(pad)
				for _, gantryName in
					{
						"GantryPostL_" .. tostring(i),
						"GantryPostR_" .. tostring(i),
						"GantryBar_" .. tostring(i),
					}
				do
					local gp = propsFolder:FindFirstChild(gantryName)
					if gp ~= nil and gp:IsA("BasePart") then
						(gp :: BasePart).CastShadow = true
					end
				end
				if
					onPromptLaunchPad ~= nil
					and pad:FindFirstChildOfClass("ProximityPrompt") == nil
				then
					local lp = Instance.new("ProximityPrompt")
					lp.ActionText = "LAUNCH!"
					lp.ObjectText = string.format("Launch Pad %02d", i)
					lp.HoldDuration = 0
					lp.MaxActivationDistance = 10
					lp.Parent = pad
					lp.Triggered:Connect(onPromptLaunchPad)
				end
				-- FP5 item 161: Rocket Inspection on the gantry post —
				-- COPY LOADOUT STYLE shows the exact build and equips
				-- any already-owned cosmetics from that pilot.
				if onPromptInspectPad ~= nil then
					local gantryPost = propsFolder:FindFirstChild("GantryPostR_" .. tostring(i))
					if
						gantryPost ~= nil
						and gantryPost:FindFirstChildOfClass("ProximityPrompt") == nil
					then
						local inspectPrompt = Instance.new("ProximityPrompt")
						inspectPrompt.ActionText = "COPY LOADOUT STYLE"
						inspectPrompt.ObjectText = string.format("Inspect Pad %02d", i)
						inspectPrompt.HoldDuration = 0
						inspectPrompt.MaxActivationDistance = 9
						inspectPrompt.Parent = gantryPost
						inspectPrompt.Triggered:Connect(function(plr: Player)
							onPromptInspectPad(plr, i)
						end)
					end
				end
			end
		end
	end

	-- Row 144: Canyon Overlook viewing deck along the north edge.
	local overlook = Instance.new("Folder")
	overlook.Name = "CanyonOverlook"
	overlook.Parent = hub
	makeHubPart(
		"OverlookDeck",
		Vector3.new(104, 0.5, 7),
		CFrame.new(0, 0.25, -48),
		Color3.fromRGB(166, 172, 180),
		Enum.Material.Concrete,
		overlook,
		true
	)
	for seg = -4, 4 do
		local gx = seg * 12
		makeHubPart(
			"OverlookGlass_" .. tostring(seg),
			Vector3.new(11.4, 3.8, 0.35),
			CFrame.new(gx, 2.4, -50.8),
			Color3.fromRGB(168, 226, 255),
			Enum.Material.Glass,
			overlook,
			true,
			0.55
		)
		makeHubPart(
			"OverlookPost_" .. tostring(seg),
			Vector3.new(0.5, 4.2, 0.5),
			CFrame.new(gx + 5.9, 2.5, -50.8),
			Color3.fromRGB(72, 82, 98),
			Enum.Material.Metal,
			overlook,
			true
		)
	end
	makeHubPart(
		"OverlookTopRail",
		Vector3.new(108, 0.35, 0.6),
		CFrame.new(0, 4.45, -50.8),
		Color3.fromRGB(220, 228, 238),
		Enum.Material.Metal,
		overlook,
		true
	)
	local overlookSign = makeHubPart(
		"CanyonOverlookSign",
		Vector3.new(10, 2.5, 0.8),
		CFrame.new(0, 6.4, -50.6),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		overlook,
		false
	)
	makeSurfaceBoard(
		overlookSign,
		Enum.NormalId.Front,
		"CANYON OVERLOOK",
		"WATCH LIVE ROCKETS BLAST PAST!",
		Color3.fromRGB(56, 189, 248),
		85
	)
	for _, tx in { -20, 20 } do
		makeHubPart(
			"TelescopePost",
			Vector3.new(0.5, 3, 0.5),
			CFrame.new(tx, 1.5, -49.2),
			Color3.fromRGB(82, 92, 108),
			Enum.Material.Metal,
			overlook,
			false
		)
		local tube = makeHubPart(
			"TelescopeTube",
			Vector3.new(0.7, 3.4, 0.7),
			CFrame.new(tx, 3.4, -49.6) * CFrame.Angles(math.rad(52), 0, 0),
			Color3.fromRGB(212, 220, 232),
			Enum.Material.Metal,
			overlook,
			false
		)
		tube.Shape = Enum.PartType.Cylinder
	end

	-- Rows 126/127/130/131: podium plaza due north of spawn + leaderboard
	-- boards behind it, all TextScaled inside padded boards.
	local plaza = Instance.new("Folder")
	plaza.Name = "LeaderboardPlaza"
	plaza.Parent = hub
	makeHubPart(
		"PlazaBase",
		Vector3.new(30, 0.6, 14),
		CFrame.new(0, 0.5, -24),
		Color3.fromRGB(146, 150, 158),
		Enum.Material.Cobblestone,
		plaza,
		true
	)
	local podiumCaps: { [number]: Color3 } = {
		Color3.fromRGB(238, 192, 48),
		Color3.fromRGB(196, 206, 218),
		Color3.fromRGB(205, 127, 50),
	}
	local podiumTrims: { [number]: Color3 } = {
		Color3.fromRGB(255, 228, 120),
		Color3.fromRGB(228, 236, 245),
		Color3.fromRGB(238, 168, 92),
	}
	for _, spec in HubLayout.PODIUM_RANKS do
		local block = makeHubPart(
			"Podium_" .. tostring(spec.rank),
			Vector3.new(7.8, spec.h, 7.8),
			CFrame.new(spec.x, spec.h * 0.5 + 0.8, -23),
			Color3.fromRGB(108, 114, 126),
			Enum.Material.Concrete,
			plaza,
			true
		)
		makeHubPart(
			"PodiumCap_" .. tostring(spec.rank),
			Vector3.new(8.2, 0.45, 8.2),
			CFrame.new(spec.x, spec.h + 0.85, -23),
			podiumCaps[spec.rank],
			Enum.Material.Metal,
			plaza,
			true
		)
		makeSurfaceBoard(
			block,
			Enum.NormalId.Back,
			spec.label,
			"OPEN SLOT",
			podiumTrims[spec.rank],
			75
		)
	end
	-- Row 126: golden spotlight rigged over the #1 step.
	local spotHost = makeHubPart(
		"PodiumSpotlight",
		Vector3.new(2.4, 1, 2.4),
		CFrame.new(0, 15, -23) * CFrame.Angles(math.rad(-90), 0, 0),
		Color3.fromRGB(52, 58, 72),
		Enum.Material.Metal,
		plaza,
		false
	)
	local spot = Instance.new("SpotLight")
	spot.Name = "PodiumSpot"
	spot.Angle = 34
	spot.Brightness = 3
	spot.Range = 34
	spot.Color = Color3.fromRGB(255, 214, 110)
	spot.Parent = spotHost
	makeHubPart(
		"PodiumSpotlightRing",
		Vector3.new(5.2, 0.18, 5.2),
		CFrame.new(0, 5.32, -23),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		plaza,
		false,
		0.45
	)
	local boardSpecs = {
		{
			name = "Board_BestDistance",
			x = -21,
			title = "BEST DISTANCE",
			color = Color3.fromRGB(56, 189, 248),
		},
		{
			name = "Board_BestScore",
			x = -7,
			title = "BEST SCORE",
			color = Color3.fromRGB(252, 212, 44),
		},
		{
			name = "Board_CotD",
			x = 7,
			title = "COURSE OF THE DAY",
			color = Color3.fromRGB(246, 118, 24),
		},
		{
			name = "Board_RaceWins",
			x = 21,
			title = "WEEKLY RACE WINS",
			color = Color3.fromRGB(232, 54, 68),
		},
	}
	for _, bSpec in boardSpecs do
		local board = makeHubPart(
			bSpec.name,
			Vector3.new(12, 7, 0.9),
			CFrame.new(bSpec.x, 8, -32),
			Color3.fromRGB(24, 34, 52),
			Enum.Material.Metal,
			plaza,
			true
		)
		makeSurfaceBoard(
			board,
			Enum.NormalId.Back,
			bSpec.title,
			"Fly to claim #1!",
			bSpec.color,
			85
		)
		makeHubPart(
			bSpec.name .. "PostL",
			Vector3.new(0.8, 5, 0.8),
			CFrame.new(bSpec.x - 4.5, 2.5, -32),
			Color3.fromRGB(72, 82, 98),
			Enum.Material.Metal,
			plaza,
			true
		)
		makeHubPart(
			bSpec.name .. "PostR",
			Vector3.new(0.8, 5, 0.8),
			CFrame.new(bSpec.x + 4.5, 2.5, -32),
			Color3.fromRGB(72, 82, 98),
			Enum.Material.Metal,
			plaza,
			true
		)
	end

	-- Rows 138/139: COURSE OF THE DAY steel truss archway, holo curtain,
	-- dynamic #1 sign, and a trigger pad the prompt only arms from.
	local cotdZone = HubLayout.ZONE_BY_ID["cotdArch"]
	local cotdArch = Instance.new("Model")
	cotdArch.Name = "CotDArchway"
	cotdArch.Parent = hub
	local trussCol = Color3.fromRGB(92, 104, 124)
	makeHubPart(
		"ArchPillarL",
		Vector3.new(2.2, 14, 2.2),
		CFrame.new(cotdZone.x, 7, cotdZone.z - 6.5),
		trussCol,
		Enum.Material.Metal,
		cotdArch,
		true
	)
	makeHubPart(
		"ArchPillarR",
		Vector3.new(2.2, 14, 2.2),
		CFrame.new(cotdZone.x, 7, cotdZone.z + 6.5),
		trussCol,
		Enum.Material.Metal,
		cotdArch,
		true
	)
	for _, beamY in { 5.5, 9.5, 13 } do
		makeHubPart(
			"ArchTrussBeam",
			Vector3.new(1.1, 1.1, 14.2),
			CFrame.new(cotdZone.x, beamY, cotdZone.z),
			trussCol,
			Enum.Material.Metal,
			cotdArch,
			false
		)
	end
	makeHubPart(
		"ArchTrussDiagA",
		Vector3.new(0.8, 0.8, 10),
		CFrame.new(cotdZone.x, 7.5, cotdZone.z) * CFrame.Angles(math.rad(38), 0, 0),
		Color3.fromRGB(56, 130, 200),
		Enum.Material.Metal,
		cotdArch,
		false
	)
	makeHubPart(
		"ArchTrussDiagB",
		Vector3.new(0.8, 0.8, 10),
		CFrame.new(cotdZone.x, 7.5, cotdZone.z) * CFrame.Angles(math.rad(-38), 0, 0),
		Color3.fromRGB(56, 130, 200),
		Enum.Material.Metal,
		cotdArch,
		false
	)
	makeHubPart(
		"ArchStripL",
		Vector3.new(0.35, 13, 0.35),
		CFrame.new(cotdZone.x - 1.2, 7, cotdZone.z - 6.5),
		Color3.fromRGB(56, 208, 255),
		Enum.Material.Neon,
		cotdArch,
		false
	)
	makeHubPart(
		"ArchStripR",
		Vector3.new(0.35, 13, 0.35),
		CFrame.new(cotdZone.x - 1.2, 7, cotdZone.z + 6.5),
		Color3.fromRGB(56, 208, 255),
		Enum.Material.Neon,
		cotdArch,
		false
	)
	makeHubPart(
		"CotDHoloCurtain",
		Vector3.new(0.5, 12, 11),
		CFrame.new(cotdZone.x, 6.5, cotdZone.z),
		Color3.fromRGB(56, 208, 255),
		Enum.Material.Neon,
		cotdArch,
		false,
		0.62
	)
	makeHubPart(
		"CotDHoloCurtainGold",
		Vector3.new(0.4, 12, 5),
		CFrame.new(cotdZone.x, 6.5, cotdZone.z),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		cotdArch,
		false,
		0.72
	)
	local archTop = makeHubPart(
		"ArchHeader",
		Vector3.new(2.6, 3.4, 16),
		CFrame.new(cotdZone.x, 15.4, cotdZone.z),
		Color3.fromRGB(26, 36, 56),
		Enum.Material.Metal,
		cotdArch,
		false
	)
	cotdArchBodyRef = makeSurfaceBoard(
		archTop,
		Enum.NormalId.Left,
		"COURSE OF THE DAY",
		HubLayout.cotdArchBody(0),
		Color3.fromRGB(255, 224, 120),
		85
	)
	local cotdPromptHost = makeHubPart(
		"CotDPromptHost",
		Vector3.new(8, 0.5, 10),
		CFrame.new(cotdZone.x, 0.25, cotdZone.z),
		Color3.fromRGB(246, 148, 24),
		Enum.Material.SmoothPlastic,
		cotdArch,
		false,
		0.4
	)
	local cotdPrompt = Instance.new("ProximityPrompt")
	cotdPrompt.ActionText = "Fly Daily Course"
	cotdPrompt.ObjectText = "Course of the Day Archway"
	cotdPrompt.HoldDuration = 0
	cotdPrompt.MaxActivationDistance = HubLayout.COTD_PROMPT_DISTANCE
	cotdPrompt.Parent = cotdPromptHost
	cotdPrompt.Triggered:Connect(onPromptCotD)

	-- Rows 70/71/158: 4-slot glowing RACE PAD grid, spinning RACE!
	-- hologram, queue sign, and prompt.
	local raceZone = HubLayout.ZONE_BY_ID["racePad"]
	local racePad = makeHubPart(
		"HubRacePad",
		Vector3.new(13, 0.8, 13),
		CFrame.new(raceZone.x, 0.4, raceZone.z),
		Color3.fromRGB(42, 52, 74),
		Enum.Material.Concrete,
		hub,
		true
	)
	local raceGlowBorder = makeHubPart(
		"RacePadBorder",
		Vector3.new(14, 0.3, 14),
		CFrame.new(raceZone.x, 0.15, raceZone.z),
		Color3.fromRGB(232, 54, 68),
		Enum.Material.Neon,
		hub,
		false
	)
	table.clear(raceSlotRefs)
	for slot = 1, HubLayout.RACE_PAD_SLOTS do
		local off = HubLayout.raceSlotOffset(slot)
		local tile = makeHubPart(
			"RaceSlot" .. tostring(slot),
			Vector3.new(5.4, 0.25, 5.4),
			CFrame.new(raceZone.x + off.x, 0.92, raceZone.z + off.z),
			Color3.fromRGB(36, 44, 62),
			Enum.Material.SmoothPlastic,
			hub,
			false
		)
		table.insert(raceSlotRefs, tile)
		local slotGui = Instance.new("SurfaceGui")
		slotGui.Name = "SlotSign"
		slotGui.Face = Enum.NormalId.Top
		slotGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		slotGui.PixelsPerStud = 18
		slotGui.MaxDistance = 60
		slotGui.Parent = tile
		local slotLbl = Instance.new("TextLabel")
		slotLbl.Size = UDim2.fromScale(1, 0.5)
		slotLbl.Position = UDim2.fromScale(0, 0.25)
		slotLbl.BackgroundTransparency = 1
		slotLbl.Font = Enum.Font.FredokaOne
		slotLbl.Text = "SLOT " .. tostring(slot)
		slotLbl.TextColor3 = Color3.fromRGB(255, 198, 96)
		slotLbl.TextScaled = true
		slotLbl.Parent = slotGui
	end
	local hologram = makeHubPart(
		"RaceHologram",
		Vector3.new(7.5, 3, 0.5),
		CFrame.new(raceZone.x, 10.5, raceZone.z),
		Color3.fromRGB(56, 208, 255),
		Enum.Material.Neon,
		hub,
		false,
		1
	)
	raceHologramRef = hologram
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local holoGui = Instance.new("SurfaceGui")
		holoGui.Name = "RaceHoloGui_" .. face.Name
		holoGui.Face = face
		holoGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		holoGui.PixelsPerStud = 22
		holoGui.MaxDistance = 90
		holoGui.Parent = hologram
		local holoLbl = Instance.new("TextLabel")
		holoLbl.Size = UDim2.fromScale(1, 1)
		holoLbl.BackgroundTransparency = 1
		holoLbl.Font = Enum.Font.FredokaOne
		holoLbl.Text = "RACE!"
		holoLbl.TextColor3 = Color3.fromRGB(56, 208, 255)
		holoLbl.TextStrokeColor3 = Color3.fromRGB(10, 40, 70)
		holoLbl.TextStrokeTransparency = 0.2
		holoLbl.TextScaled = true
		holoLbl.Parent = holoGui
	end
	makeHubPart(
		"RacePadSignPost",
		Vector3.new(0.8, 2.4, 0.8),
		CFrame.new(raceZone.x - 7.2, 1.2, raceZone.z),
		Color3.fromRGB(72, 82, 98),
		Enum.Material.Metal,
		hub,
		true
	)
	local raceSignBoard = makeHubPart(
		"RacePadSignBoard",
		Vector3.new(1, 5.2, 11),
		CFrame.new(raceZone.x - 7.2, 4.4, raceZone.z),
		Color3.fromRGB(22, 32, 52),
		Enum.Material.Metal,
		hub,
		true
	)
	local raceBodyLbl = makeSurfaceBoard(
		raceSignBoard,
		Enum.NormalId.Left,
		"RACE PAD",
		"FFA / 2v2\n0/4 READY",
		Color3.fromRGB(255, 198, 96),
		75
	)
	raceBodyLbl.TextWrapped = true
	racePadBorderRef = raceGlowBorder
	racePadSignRef = raceBodyLbl
	local racePrompt = Instance.new("ProximityPrompt")
	racePrompt.ActionText = "Queue Race (FFA / 2v2)"
	racePrompt.ObjectText = "Multiplayer Race Pad"
	racePrompt.HoldDuration = 0
	racePrompt.MaxActivationDistance = 10
	racePrompt.Parent = racePad
	racePrompt.Triggered:Connect(function(plr: Player)
		raceGlowBorder.Color = Color3.fromRGB(34, 214, 112)
		raceBodyLbl.Text = "1/4 READY\nLOBBY OPEN..."
		onPromptRacePad(plr)
	end)

	-- Rows 140/159: Jumbotron on dual steel legs with LED bezel, facing
	-- spawn, and a segmented light-bar up both pillars (the coop meter's
	-- only 3D presence; its sign stays retired per rows 101/141).
	local jumboZone = HubLayout.ZONE_BY_ID["jumbotron"]
	local jumboBaseCF = CFrame.lookAt(
		Vector3.new(jumboZone.x, 0, jumboZone.z),
		Vector3.new(HubLayout.SPAWN_X, 0, HubLayout.SPAWN_Z)
	)
	for _, legX in { -7.5, 7.5 } do
		makeHubPart(
			"JumboLeg",
			Vector3.new(1.4, 21, 1.4),
			jumboBaseCF * CFrame.new(legX, 10.5, 0),
			Color3.fromRGB(68, 76, 90),
			Enum.Material.Metal,
			propsFolder,
			true
		)
	end
	for _, braceY in { 5, 10 } do
		makeHubPart(
			"JumboBrace",
			Vector3.new(15, 0.7, 0.7),
			jumboBaseCF * CFrame.new(0, braceY, 0),
			Color3.fromRGB(68, 76, 90),
			Enum.Material.Metal,
			propsFolder,
			false
		)
	end
	table.clear(jumboLightBarRefs)
	for _, legX in { -7.5, 7.5 } do
		for segIdx = 1, HubLayout.LIGHT_BAR_SEGMENTS do
			local segPart = makeHubPart(
				"JumboLightBar_" .. tostring(segIdx),
				Vector3.new(0.55, 1.05, 0.35),
				jumboBaseCF * CFrame.new(legX, 1.4 + segIdx * 1.3, -0.85),
				Color3.fromRGB(40, 44, 52),
				Enum.Material.Neon,
				propsFolder,
				false,
				0.55
			)
			table.insert(jumboLightBarRefs, segPart)
		end
	end
	makeHubPart(
		"JumboBezel",
		Vector3.new(19.6, 10.5, 1.4),
		jumboBaseCF * CFrame.new(0, 16, 0),
		Color3.fromRGB(44, 52, 68),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	local jumbotron = makeHubPart(
		"HubJumbotron",
		Vector3.new(18, 9.8, 0.5),
		jumboBaseCF * CFrame.new(0, 16, -0.72),
		Color3.fromRGB(12, 18, 32),
		Enum.Material.SmoothPlastic,
		hub,
		false
	)
	makeSurfaceBoard(
		jumbotron,
		Enum.NormalId.Back,
		"DEMOLITION JUMBOTRON",
		"TODAY'S COURSE OF THE DAY\nTap LAUNCH! or SPECTATE!",
		Color3.fromRGB(36, 198, 255),
		100
	)

	-- Rows 132-135: four populated pedestals (dark columns, glass domes,
	-- up-spotlights, Robux plaques) under a bold overhead banner.
	local pedFolder = hub:FindFirstChild("CosmeticPedestals")
	if pedFolder == nil then
		pedFolder = Instance.new("Folder")
		pedFolder.Name = "CosmeticPedestals"
		pedFolder.Parent = hub
	end
	local pedInst = pedFolder :: Instance
	makeHubPart(
		"PedestalBannerPostL",
		Vector3.new(0.8, 11, 0.8),
		CFrame.new(HubLayout.PEDESTAL_X, 5.5, -23.5),
		Color3.fromRGB(72, 82, 98),
		Enum.Material.Metal,
		pedInst,
		true
	)
	makeHubPart(
		"PedestalBannerPostR",
		Vector3.new(0.8, 11, 0.8),
		CFrame.new(HubLayout.PEDESTAL_X, 5.5, 14.5),
		Color3.fromRGB(72, 82, 98),
		Enum.Material.Metal,
		pedInst,
		true
	)
	local pedBanner = makeHubPart(
		"PedestalBanner",
		Vector3.new(1, 3.6, 40),
		CFrame.new(HubLayout.PEDESTAL_X, 10.8, HubLayout.PEDESTAL_BANNER_Z),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		pedInst,
		false
	)
	makeSurfaceBoard(
		pedBanner,
		Enum.NormalId.Left,
		"DAILY FEATURED SHOP",
		"ROTATES IN 23:59:59",
		Color3.fromRGB(252, 212, 44),
		95
	)
	for i = 1, HubLayout.PEDESTAL_COUNT do
		local def = HubLayout.pedestalDef(i)
		local pos = HubLayout.pedestalPosition(i)
		local baseY = 0
		makeHubPart(
			"PedestalPlinth_" .. tostring(i),
			Vector3.new(4.6, 0.5, 4.6),
			CFrame.new(pos.x, baseY + 0.25, pos.z),
			Color3.fromRGB(30, 36, 50),
			Enum.Material.Metal,
			pedInst,
			true
		)
		local existingPed = pedInst:FindFirstChild("Pedestal_" .. tostring(i))
		local column: BasePart
		if existingPed ~= nil and existingPed:IsA("BasePart") then
			existingPed.CFrame = CFrame.new(pos.x, baseY + 2.1, pos.z)
			existingPed.Size = Vector3.new(3.6, 3.2, 3.6)
			existingPed.Color = Color3.fromRGB(38, 46, 64)
			existingPed.Material = Enum.Material.Metal
			column = existingPed
		else
			column = makeHubPart(
				"Pedestal_" .. tostring(i),
				Vector3.new(3.6, 3.2, 3.6),
				CFrame.new(pos.x, baseY + 2.1, pos.z),
				Color3.fromRGB(38, 46, 64),
				Enum.Material.Metal,
				pedInst,
				true
			)
		end
		makeHubPart(
			"PedestalGlowRing_" .. tostring(i),
			Vector3.new(4.0, 0.28, 4.0),
			CFrame.new(pos.x, baseY + 3.8, pos.z),
			Color3.fromRGB(168, 92, 248),
			Enum.Material.Neon,
			pedInst,
			false
		)
		local dome = makeHubPart(
			"PedestalGlassDome_" .. tostring(i),
			Vector3.new(4.2, 5.2, 4.2),
			CFrame.new(pos.x, baseY + 6.4, pos.z),
			Color3.fromRGB(196, 232, 255),
			Enum.Material.Glass,
			pedInst,
			false,
			0.74
		)
		dome.Shape = Enum.PartType.Ball
		buildPedestalCosmeticModel(pedInst, CFrame.new(pos.x, baseY + 3.7, pos.z), i)
		local pedSpotHost = makeHubPart(
			"PedestalSpotlight_" .. tostring(i),
			Vector3.new(0.8, 0.4, 0.8),
			CFrame.new(pos.x - 1.4, baseY + 4.0, pos.z) * CFrame.Angles(math.rad(90), 0, 0),
			Color3.fromRGB(52, 58, 72),
			Enum.Material.Metal,
			pedInst,
			false
		)
		local pedSpot = Instance.new("SpotLight")
		pedSpot.Name = "PedestalUpSpot"
		pedSpot.Angle = 42
		pedSpot.Brightness = 2
		pedSpot.Range = 13
		pedSpot.Color = Color3.fromRGB(255, 228, 170)
		pedSpot.Parent = pedSpotHost
		local plaque = makeHubPart(
			"PedestalPlaque_" .. tostring(i),
			Vector3.new(0.5, 2.4, 5.6),
			CFrame.new(pos.x - 2.05, baseY + 2.1, pos.z),
			Color3.fromRGB(22, 30, 48),
			Enum.Material.Metal,
			pedInst,
			false
		)
		makeSurfaceBoard(
			plaque,
			Enum.NormalId.Left,
			def.label,
			"◆ " .. tostring(def.priceRobux),
			Color3.fromRGB(252, 212, 44),
			60
		)
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Inspect Cosmetic"
		prompt.ObjectText = def.label
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = HubLayout.PEDESTAL_PROMPT_DISTANCE
		prompt.Parent = column
		prompt.Triggered:Connect(function(plr: Player)
			onPromptPedestal(plr, i)
		end)
	end

	-- Row 143: dedicated GARAGE HANGAR with neon sign and open bay.
	local hangarX, hangarZ = -48, 34
	local hangarSteel = Color3.fromRGB(78, 88, 106)
	makeHubPart(
		"HangarPillarL",
		Vector3.new(3, 13, 3),
		CFrame.new(hangarX, 6.5, hangarZ - 9),
		hangarSteel,
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"HangarPillarR",
		Vector3.new(3, 13, 3),
		CFrame.new(hangarX, 6.5, hangarZ + 9),
		hangarSteel,
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"HangarBackWall",
		Vector3.new(1, 11, 20),
		CFrame.new(hangarX - 7.5, 5.5, hangarZ),
		Color3.fromRGB(96, 104, 118),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"HangarSideWallL",
		Vector3.new(13, 6, 1),
		CFrame.new(hangarX - 1.5, 3, hangarZ - 9.5),
		Color3.fromRGB(88, 96, 110),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"HangarSideWallR",
		Vector3.new(13, 6, 1),
		CFrame.new(hangarX - 1.5, 3, hangarZ + 9.5),
		Color3.fromRGB(88, 96, 110),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"HangarRoof",
		Vector3.new(15, 0.7, 21),
		CFrame.new(hangarX - 1, 13.1, hangarZ),
		Color3.fromRGB(58, 66, 82),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	local hangarLint = makeHubPart(
		"HangarLintel",
		Vector3.new(3.4, 3.4, 22),
		CFrame.new(hangarX, 14.2, hangarZ),
		Color3.fromRGB(24, 36, 58),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeSurfaceBoard(
		hangarLint,
		Enum.NormalId.Right,
		"ROCKET GARAGE",
		"UPGRADE 4 TRACKS • OPEN BAY",
		Color3.fromRGB(56, 189, 248),
		95
	)
	makeHubPart(
		"HangarNeonStrip",
		Vector3.new(0.4, 0.5, 20),
		CFrame.new(hangarX + 1.9, 12.2, hangarZ),
		Color3.fromRGB(56, 208, 255),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	makeHubPart(
		"HangarFloorTrim",
		Vector3.new(12, 0.2, 14),
		CFrame.new(hangarX, 0.1, hangarZ),
		Color3.fromRGB(246, 196, 24),
		Enum.Material.SmoothPlastic,
		propsFolder,
		false
	)
	local hangarFloor = makeHubPart(
		"HangarFloor",
		Vector3.new(11, 0.35, 13),
		CFrame.new(hangarX, 0.2, hangarZ),
		Color3.fromRGB(70, 60, 52),
		Enum.Material.Concrete,
		propsFolder,
		true
	)
	local displayRocket = FieldBuilder.buildRocketMorphModel(
		propsFolder,
		CFrame.new(hangarX - 2, 0.4, hangarZ),
		TrackSystem.defaultLevels(),
		"",
		0
	)
	displayRocket.Name = "GarageDisplayRocket"
	if onPromptGarage ~= nil then
		local garagePrompt = Instance.new("ProximityPrompt")
		garagePrompt.ActionText = "Open Garage"
		garagePrompt.ObjectText = "Rocket Garage Hangar"
		garagePrompt.HoldDuration = 0
		garagePrompt.MaxActivationDistance = 9
		garagePrompt.Parent = hangarFloor
		garagePrompt.Triggered:Connect(onPromptGarage)
	end

	-- Row 148: CODES terminal kiosk at the south end of the pedestal row.
	local codesZone = HubLayout.ZONE_BY_ID["codesTerminal"]
	local codesKiosk = makeHubPart(
		"CodesTerminal",
		Vector3.new(2.2, 5, 3.4),
		CFrame.new(codesZone.x, 2.5, codesZone.z),
		Color3.fromRGB(36, 44, 62),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	local codesScreen = makeHubPart(
		"CodesTerminalScreen",
		Vector3.new(0.4, 4, 6),
		CFrame.new(codesZone.x - 1.3, 3.2, codesZone.z),
		Color3.fromRGB(22, 30, 48),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	makeSurfaceBoard(
		codesScreen,
		Enum.NormalId.Left,
		"CODES",
		"REDEEM HERE\nDAILY / CODES TAB",
		Color3.fromRGB(56, 208, 255),
		70
	)
	if onPromptCodes ~= nil then
		local codesPrompt = Instance.new("ProximityPrompt")
		codesPrompt.ActionText = "Redeem Code"
		codesPrompt.ObjectText = "Codes Terminal"
		codesPrompt.HoldDuration = 0
		codesPrompt.MaxActivationDistance = 8
		codesPrompt.Parent = codesKiosk
		codesPrompt.Triggered:Connect(onPromptCodes)
	end

	-- Row 147: DAILY REWARD chest beside spawn with a pulsing "!" marker.
	local chestZone = HubLayout.ZONE_BY_ID["dailyChest"]
	local chest = makeHubPart(
		"DailyRewardChest",
		Vector3.new(4, 2.6, 3),
		CFrame.new(chestZone.x, 1.3, chestZone.z),
		Color3.fromRGB(196, 112, 36),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"DailyChestLid",
		Vector3.new(4.3, 1, 3.3),
		CFrame.new(chestZone.x, 3.1, chestZone.z),
		Color3.fromRGB(142, 80, 24),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	makeHubPart(
		"DailyChestLatch",
		Vector3.new(0.8, 1.2, 0.3),
		CFrame.new(chestZone.x, 2.5, chestZone.z + 1.65),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	makeHubPart(
		"DailyChestSignPostL",
		Vector3.new(0.4, 4.6, 0.4),
		CFrame.new(chestZone.x - 2.6, 2.3, chestZone.z - 0.6),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	makeHubPart(
		"DailyChestSignPostR",
		Vector3.new(0.4, 4.6, 0.4),
		CFrame.new(chestZone.x + 2.6, 2.3, chestZone.z - 0.6),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	local chestSign = makeHubPart(
		"DailyChestSign",
		Vector3.new(6, 3, 0.5),
		CFrame.new(chestZone.x, 5.4, chestZone.z - 0.6),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	makeSurfaceBoard(
		chestSign,
		Enum.NormalId.Front,
		"DAILY REWARD",
		"TAP TO CLAIM!",
		Color3.fromRGB(252, 212, 44),
		70
	)
	table.clear(dailyExclaimRefs)
	local exclaimBar = makeHubPart(
		"DailyExclaimBar",
		Vector3.new(0.5, 1.9, 0.5),
		CFrame.new(chestZone.x, 8.4, chestZone.z),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	local exclaimDot = makeHubPart(
		"DailyExclaimDot",
		Vector3.new(0.62, 0.62, 0.62),
		CFrame.new(chestZone.x, 7.1, chestZone.z),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	table.insert(dailyExclaimRefs, exclaimBar)
	table.insert(dailyExclaimRefs, exclaimDot)
	if onPromptDailyChest ~= nil then
		local dailyPrompt = Instance.new("ProximityPrompt")
		dailyPrompt.ActionText = "Claim Daily Reward"
		dailyPrompt.ObjectText = "Daily Reward Chest"
		dailyPrompt.HoldDuration = 0
		dailyPrompt.MaxActivationDistance = 8
		dailyPrompt.Parent = chest
		dailyPrompt.Triggered:Connect(onPromptDailyChest)
	end

	-- FP5 item 159: DAILY REWARD glowing supply crate beside the chest
	-- with a floating green arrow while a claim is outstanding.
	local crateX = chestZone.x + 4.6
	local crateZ = chestZone.z + 0.6
	makeHubPart(
		"DailySupplyCrate",
		Vector3.new(3.2, 2.4, 3.2),
		CFrame.new(crateX, 1.2, crateZ),
		Color3.fromRGB(34, 158, 74),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"DailySupplyCrateTrim",
		Vector3.new(3.5, 0.5, 3.5),
		CFrame.new(crateX, 2.2, crateZ),
		Color3.fromRGB(34, 214, 112),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	local arrowShaft = makeHubPart(
		"DailySupplyArrowShaft",
		Vector3.new(0.55, 1.8, 0.55),
		CFrame.new(crateX, 6.4, crateZ),
		Color3.fromRGB(34, 214, 112),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	local arrowHead = Instance.new("WedgePart")
	arrowHead.Name = "DailySupplyArrowHead"
	arrowHead.Anchored = true
	arrowHead.CanCollide = false
	arrowHead.CanQuery = false
	arrowHead.CanTouch = false
	arrowHead.CastShadow = false
	arrowHead.Size = Vector3.new(1.8, 1.6, 1.8)
	arrowHead.CFrame = CFrame.new(crateX, 4.9, crateZ) * CFrame.Angles(math.pi, 0, 0)
	arrowHead.Color = Color3.fromRGB(34, 214, 112)
	arrowHead.Material = Enum.Material.Neon
	arrowHead.Parent = propsFolder
	table.insert(dailyExclaimRefs, arrowShaft)
	table.insert(dailyExclaimRefs, arrowHead)

	-- FP5 item 160: CONTRACTS mission board near the Garage Hangar
	-- with pinned paper/holo cards. Body text is set client-locally
	-- per viewer (each pilot sees their own 3 active contracts).
	local contractsZone = HubLayout.ZONE_BY_ID["contractsBoard"]
	local contractsBoard = makeHubPart(
		"ContractsMissionBoard",
		Vector3.new(0.8, 7, 14),
		CFrame.new(contractsZone.x, 5.5, contractsZone.z),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeSurfaceBoard(
		contractsBoard,
		Enum.NormalId.Right,
		"DEMOLITION CONTRACTS",
		"Fly a run to earn contracts!",
		Color3.fromRGB(249, 157, 28),
		80
	)
	for cardIdx = 1, 3 do
		makeHubPart(
			"ContractCard_" .. tostring(cardIdx),
			Vector3.new(0.25, 1.5, 3.4),
			CFrame.new(
				contractsZone.x + 0.55,
				6.8 - cardIdx * 1.7,
				contractsZone.z - 4 + cardIdx * 2.6
			) * CFrame.Angles(0, 0, math.rad((cardIdx - 2) * 4)),
			Color3.fromRGB(168, 232, 255),
			Enum.Material.Neon,
			propsFolder,
			false,
			0.35
		)
	end
	makeHubPart(
		"ContractsBoardPostL",
		Vector3.new(0.7, 3, 0.7),
		CFrame.new(contractsZone.x, 1.5, contractsZone.z - 5),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	if onPromptContracts ~= nil then
		local contractsPrompt = Instance.new("ProximityPrompt")
		contractsPrompt.ActionText = "View Contracts"
		contractsPrompt.ObjectText = "Contracts Mission Board"
		contractsPrompt.HoldDuration = 0
		contractsPrompt.MaxActivationDistance = 9
		contractsPrompt.Parent = contractsBoard
		contractsPrompt.Triggered:Connect(onPromptContracts)
	end

	-- FP5 item 155: HALL OF RECORDS wall east of the podium plaza.
	-- Body text is set client-locally per viewer from their profile.
	local hallZone = HubLayout.ZONE_BY_ID["hallOfRecords"]
	local hallWall = makeHubPart(
		"HallOfRecordsWall",
		Vector3.new(16, 9, 0.8),
		CFrame.new(hallZone.x, 5.5, hallZone.z),
		Color3.fromRGB(28, 32, 48),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeSurfaceBoard(
		hallWall,
		Enum.NormalId.Front,
		"HALL OF RECORDS",
		"Fly to set your records!",
		Color3.fromRGB(252, 212, 44),
		85
	)
	makeHubPart(
		"HallTrimTop",
		Vector3.new(16.6, 0.6, 1.1),
		CFrame.new(hallZone.x, 10.2, hallZone.z),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	makeHubPart(
		"HallPostL",
		Vector3.new(0.9, 3, 0.9),
		CFrame.new(hallZone.x - 6, 1.5, hallZone.z),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"HallPostR",
		Vector3.new(0.9, 3, 0.9),
		CFrame.new(hallZone.x + 6, 1.5, hallZone.z),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		true
	)

	-- FP5 item 153: SERVER KING THRONE / VIP lounge pad on the Canyon
	-- Overlook — golden throne, golden railing, telescope viewpoint.
	local throneZone = HubLayout.ZONE_BY_ID["kingThrone"]
	local throneGold = Color3.fromRGB(232, 184, 42)
	makeHubPart(
		"KingThronePlatform",
		Vector3.new(10, 0.6, 7),
		CFrame.new(throneZone.x, 0.8, throneZone.z),
		Color3.fromRGB(146, 150, 158),
		Enum.Material.Concrete,
		propsFolder,
		true
	)
	makeHubPart(
		"KingThroneSeat",
		Vector3.new(3.4, 0.8, 3),
		CFrame.new(throneZone.x, 1.7, throneZone.z),
		Color3.fromRGB(178, 34, 52),
		Enum.Material.SmoothPlastic,
		propsFolder,
		true
	)
	makeHubPart(
		"KingThroneBack",
		Vector3.new(3.6, 5.2, 0.7),
		CFrame.new(throneZone.x, 4.2, throneZone.z + 1.6),
		throneGold,
		Enum.Material.Metal,
		propsFolder,
		true
	)
	local throneCrownBall = makeHubPart(
		"KingThroneCrownBall",
		Vector3.new(1.2, 1.2, 1.2),
		CFrame.new(throneZone.x, 7.3, throneZone.z + 1.6),
		throneGold,
		Enum.Material.Neon,
		propsFolder,
		false
	)
	throneCrownBall.Shape = Enum.PartType.Ball

	for _, armX in { -2.1, 2.1 } do
		makeHubPart(
			"KingThroneArm",
			Vector3.new(0.7, 1.6, 3),
			CFrame.new(throneZone.x + armX, 2.6, throneZone.z),
			throneGold,
			Enum.Material.Metal,
			propsFolder,
			true
		)
	end
	for railIdx = -2, 2 do
		makeHubPart(
			"KingThroneRailPost",
			Vector3.new(0.4, 2.2, 0.4),
			CFrame.new(throneZone.x + railIdx * 2.2, 2.2, throneZone.z - 3.3),
			throneGold,
			Enum.Material.Metal,
			propsFolder,
			false
		)
	end
	makeHubPart(
		"KingThroneRailTop",
		Vector3.new(9.6, 0.35, 0.45),
		CFrame.new(throneZone.x, 3.3, throneZone.z - 3.3),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	local throneSign = makeHubPart(
		"KingThroneSign",
		Vector3.new(12, 4, 0.6),
		CFrame.new(throneZone.x, 6.2, throneZone.z + 3.4),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	throneSignRef = makeSurfaceBoard(
		throneSign,
		Enum.NormalId.Front,
		"SERVER KING THRONE",
		HubLayout.kingThroneText(nil),
		throneGold,
		85
	)

	makeHubPart(
		"KingThroneTelescopePost",
		Vector3.new(0.5, 3, 0.5),
		CFrame.new(throneZone.x + 5.2, 1.5, throneZone.z - 2.4),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	local throneTube = makeHubPart(
		"KingThroneTelescopeTube",
		Vector3.new(0.7, 3.4, 0.7),
		CFrame.new(throneZone.x + 5.2, 3.4, throneZone.z - 2.8) * CFrame.Angles(math.rad(52), 0, 0),
		Color3.fromRGB(212, 220, 232),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	throneTube.Shape = Enum.PartType.Cylinder

	-- FP5 item 154: giant neon SERVER DESTRUCTION thermometer tower
	-- beside the Jumbotron (lit by updateCoopMeter; erupts at goal).
	table.clear(coopTowerRefs)
	for segIdx = 1, HubLayout.COOP_TOWER_SEGMENTS do
		local segPart = makeHubPart(
			"CoopTowerSeg_" .. tostring(segIdx),
			Vector3.new(2.4, 1.05, 0.9),
			jumboBaseCF * CFrame.new(-13.5, 1.2 + segIdx * 1.3, -0.4),
			Color3.fromRGB(40, 44, 52),
			Enum.Material.Neon,
			propsFolder,
			false,
			0.55
		)
		table.insert(coopTowerRefs, segPart)
	end
	local coopTowerSign = makeHubPart(
		"CoopTowerSign",
		Vector3.new(10, 4, 0.6),
		jumboBaseCF * CFrame.new(-13.5, 22.5, -0.4),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	coopTowerBodyRef = makeSurfaceBoard(
		coopTowerSign,
		Enum.NormalId.Back,
		"SERVER DESTRUCTION",
		HubLayout.coopTowerText(0, 50000),
		Color3.fromRGB(52, 232, 140),
		95
	)

	-- FP5 item 170: Recent Big Runs ticker tape under the Jumbotron.
	local tickerStrip = makeHubPart(
		"RecentRunsTicker",
		Vector3.new(18, 1.7, 0.4),
		jumboBaseCF * CFrame.new(0, 10.1, -0.72),
		Color3.fromRGB(16, 20, 34),
		Enum.Material.SmoothPlastic,
		propsFolder,
		false
	)
	local tickerGui = Instance.new("SurfaceGui")
	tickerGui.Name = "TickerGui"
	tickerGui.Face = Enum.NormalId.Back
	tickerGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	tickerGui.PixelsPerStud = 24
	tickerGui.MaxDistance = 100
	tickerGui.Parent = tickerStrip
	local tickerFrame = Instance.new("Frame")
	tickerFrame.Size = UDim2.fromScale(1, 1)
	tickerFrame.BackgroundTransparency = 1
	tickerFrame.ClipsDescendants = true
	tickerFrame.Parent = tickerGui
	local tickerLbl = Instance.new("TextLabel")
	tickerLbl.Name = "TickerLabel"
	tickerLbl.Size = UDim2.fromScale(3, 1)
	tickerLbl.BackgroundTransparency = 1
	tickerLbl.Font = Enum.Font.GothamBold
	tickerLbl.Text = HubLayout.recentRunsTickerText({})
	tickerLbl.TextColor3 = Color3.fromRGB(252, 212, 44)
	tickerLbl.TextScaled = true
	tickerLbl.TextXAlignment = Enum.TextXAlignment.Left
	tickerLbl.Parent = tickerFrame
	tickerLabelRef = tickerLbl

	-- FP5 item 171: CONDEMN station — glowing demolition plunger /
	-- detonator pedestal that slams on prestige (triggerCondemnSlam).
	local condemnZone = HubLayout.ZONE_BY_ID["condemnStation"]
	makeHubPart(
		"CondemnPedestal",
		Vector3.new(7, 2.2, 7),
		CFrame.new(condemnZone.x, 1.1, condemnZone.z),
		Color3.fromRGB(58, 30, 92),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"CondemnPedestalGlow",
		Vector3.new(7.4, 0.4, 7.4),
		CFrame.new(condemnZone.x, 2.3, condemnZone.z),
		Color3.fromRGB(212, 172, 255),
		Enum.Material.Neon,
		propsFolder,
		false
	)
	for _, postDX in { -3, 3 } do
		makeHubPart(
			"CondemnGuidePost",
			Vector3.new(0.7, 11, 0.7),
			CFrame.new(condemnZone.x + postDX, 6.5, condemnZone.z),
			Color3.fromRGB(82, 92, 108),
			Enum.Material.Metal,
			propsFolder,
			true
		)
	end
	makeHubPart(
		"CondemnGuideTop",
		Vector3.new(7.4, 0.8, 0.8),
		CFrame.new(condemnZone.x, 12, condemnZone.z),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	local plungerModel = Instance.new("Model")
	plungerModel.Name = "CondemnPlunger"
	plungerModel.Parent = propsFolder
	condemnPlungerRef = plungerModel
	local plungerShaft = makeHubPart(
		"PlungerShaft",
		Vector3.new(1, 7, 1),
		CFrame.new(condemnZone.x, 8, condemnZone.z),
		Color3.fromRGB(212, 172, 255),
		Enum.Material.Neon,
		plungerModel,
		false
	)
	makeHubPart(
		"PlungerHandle",
		Vector3.new(4.4, 1.1, 1.4),
		CFrame.new(condemnZone.x, 11.8, condemnZone.z),
		Color3.fromRGB(232, 54, 68),
		Enum.Material.Metal,
		plungerModel,
		false
	)
	makeHubPart(
		"PlungerHead",
		Vector3.new(3.2, 1.6, 3.2),
		CFrame.new(condemnZone.x, 4.6, condemnZone.z),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Metal,
		plungerModel,
		false
	)
	plungerModel.PrimaryPart = plungerShaft
	condemnPlungerBaseCF = plungerModel:GetPivot()
	local condemnSign = makeHubPart(
		"CondemnStationSign",
		Vector3.new(10, 4, 0.6),
		CFrame.new(condemnZone.x, 5.2, condemnZone.z + 4.2),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	makeSurfaceBoard(
		condemnSign,
		Enum.NormalId.Front,
		"CONDEMN",
		"SLAM THE PLUNGER!\nPRESTIGE HERE",
		Color3.fromRGB(212, 172, 255),
		85
	)

	-- FP5 item 162: PHOTO SPOT backdrop with DEMOLITION DAY logo wall
	-- and a display rocket for screenshots with friends.
	local photoZone = HubLayout.ZONE_BY_ID["photoSpot"]
	local photoWall = makeHubPart(
		"PhotoSpotBackdrop",
		Vector3.new(0.8, 9, 14),
		CFrame.new(photoZone.x, 4.5, photoZone.z),
		Color3.fromRGB(24, 34, 64),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeSurfaceBoard(
		photoWall,
		Enum.NormalId.Left,
		"DEMOLITION DAY",
		"PHOTO SPOT\nSAY CHEESE, PILOT!",
		Color3.fromRGB(252, 212, 44),
		85
	)
	makeHubPart(
		"PhotoSpotPlatform",
		Vector3.new(9, 0.5, 12),
		CFrame.new(photoZone.x - 5.4, 0.25, photoZone.z),
		Color3.fromRGB(56, 120, 180),
		Enum.Material.SmoothPlastic,
		propsFolder,
		true
	)
	local photoRocket = FieldBuilder.buildRocketMorphModel(
		propsFolder,
		CFrame.new(photoZone.x - 5.4, 0.5, photoZone.z - 3.4),
		TrackSystem.defaultLevels(),
		"hazard_stripe",
		0
	)
	photoRocket.Name = "PhotoSpotRocket"

	-- FP5 item 152: Target Practice / Mini-Dummy — a spring-loaded
	-- cardboard house kids can tap/bump while waiting for friends.
	local dummyZone = HubLayout.ZONE_BY_ID["targetDummy"]
	local dummyBase = CFrame.new(dummyZone.x, 0, dummyZone.z)
	local dummyModel = Instance.new("Model")
	dummyModel.Name = "TargetPracticeDummy"
	dummyModel.Parent = propsFolder
	local dummyBody = makeHubPart(
		"DummyHouseBody",
		Vector3.new(4.6, 3.6, 4.2),
		dummyBase * CFrame.new(0, 2.6, 0),
		Color3.fromRGB(196, 154, 92),
		Enum.Material.Wood,
		dummyModel,
		false
	)
	makeHubPart(
		"DummyRoofL",
		Vector3.new(5.2, 0.5, 2.8),
		dummyBase * CFrame.new(0, 5.1, -1.1) * CFrame.Angles(math.rad(38), 0, 0),
		Color3.fromRGB(232, 54, 68),
		Enum.Material.SmoothPlastic,
		dummyModel,
		false
	)
	makeHubPart(
		"DummyRoofR",
		Vector3.new(5.2, 0.5, 2.8),
		dummyBase * CFrame.new(0, 5.1, 1.1) * CFrame.Angles(math.rad(-38), 0, 0),
		Color3.fromRGB(232, 54, 68),
		Enum.Material.SmoothPlastic,
		dummyModel,
		false
	)
	makeHubPart(
		"DummyWindow",
		Vector3.new(1.2, 1.2, 0.2),
		dummyBase * CFrame.new(-1.2, 3, 2.15),
		Color3.fromRGB(56, 208, 255),
		Enum.Material.Neon,
		dummyModel,
		false
	)
	makeHubPart(
		"DummyDoor",
		Vector3.new(1.4, 2.2, 0.2),
		dummyBase * CFrame.new(1.2, 2, 2.15),
		Color3.fromRGB(142, 96, 44),
		Enum.Material.Wood,
		dummyModel,
		false
	)
	local dummySpring = makeHubPart(
		"DummySpring",
		Vector3.new(2.2, 1.1, 2.2),
		dummyBase * CFrame.new(0, 0.55, 0),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Metal,
		dummyModel,
		false
	)
	dummySpring.Shape = Enum.PartType.Cylinder
	dummyModel.PrimaryPart = dummyBody
	dummyModel:SetAttribute("DummyKind", "cardboard_house")
	dummyPivotBaseCF = dummyModel:GetPivot()
	if onPromptDummy ~= nil then
		local dummyPrompt = Instance.new("ProximityPrompt")
		dummyPrompt.ActionText = "BOOP!"
		dummyPrompt.ObjectText = "Target Practice Dummy"
		dummyPrompt.HoldDuration = 0
		dummyPrompt.MaxActivationDistance = 8
		dummyPrompt.Parent = dummyBody
		dummyPrompt.Triggered:Connect(function(plr: Player)
			dummyBoopClock = os.clock()
			onPromptDummy(plr)
		end)
	end

	-- FP5 item 172: seasonal banner poles + bunting across spawn.
	-- HubBuilder.setSeasonalPreset recolors these in minutes.
	table.clear(seasonalBannerRefs)
	table.clear(seasonalBuntingRefs)
	for _, poleX in { -8, 8 } do
		makeHubPart(
			"SeasonalBannerPole",
			Vector3.new(0.6, 14, 0.6),
			CFrame.new(poleX, 7, HubLayout.SPAWN_Z - 2),
			Color3.fromRGB(82, 92, 108),
			Enum.Material.Metal,
			propsFolder,
			true
		)
		local banner = makeHubPart(
			"SeasonalBanner",
			Vector3.new(0.35, 6.5, 2.2),
			CFrame.new(poleX, 9.5, HubLayout.SPAWN_Z - 2),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Neon,
			propsFolder,
			false
		)
		table.insert(seasonalBannerRefs, banner)
	end
	for buntIdx = 1, 11 do
		local fracB = (buntIdx - 1) / 10
		local bx = -7.2 + fracB * 14.4
		local by = 12.6 - math.sin(fracB * math.pi) * 1.8
		local bunt = makeHubPart(
			"SeasonalBunting_" .. tostring(buntIdx),
			Vector3.new(1.1, 1.5, 0.18),
			CFrame.new(bx, by, HubLayout.SPAWN_Z - 2),
			if buntIdx % 2 == 0 then Color3.fromRGB(246, 118, 24) else Color3.fromRGB(56, 189, 248),
			Enum.Material.SmoothPlastic,
			propsFolder,
			false
		)
		table.insert(seasonalBuntingRefs, bunt)
	end

	-- FP5 item 156: animated clouds + circling birds / distant mini
	-- blimps (zero-collision decorative skybox life, driven by the
	-- ambient loop from HubLayout orbit math).
	local cloudRefs: { BasePart } = {}
	for cloudIdx = 1, HubLayout.CLOUD_COUNT do
		local cloudPart = makeHubPart(
			"HubCloud_" .. tostring(cloudIdx),
			Vector3.new(16, 3.2, 7),
			CFrame.new(0, HubLayout.cloudHeightAt(cloudIdx), -60),
			Color3.fromRGB(245, 248, 255),
			Enum.Material.SmoothPlastic,
			propsFolder,
			false,
			0.5
		)
		cloudPart.Shape = Enum.PartType.Ball
		table.insert(cloudRefs, cloudPart)
	end
	local birdRefs: { BasePart } = {}
	for birdIdx = 1, HubLayout.BIRD_COUNT do
		local birdPart = makeHubPart(
			"HubBird_" .. tostring(birdIdx),
			Vector3.new(1.6, 0.5, 0.7),
			CFrame.new(0, 32, -44),
			Color3.fromRGB(38, 44, 58),
			Enum.Material.SmoothPlastic,
			propsFolder,
			false
		)
		birdPart.Shape = Enum.PartType.Ball
		table.insert(birdRefs, birdPart)
	end
	local miniBlimpRefs: { BasePart } = {}
	for miniIdx = 1, 2 do
		local mini = makeHubPart(
			"HubMiniBlimp_" .. tostring(miniIdx),
			Vector3.new(7, 2, 2),
			CFrame.new(0, 44, -70),
			Color3.fromRGB(196, 204, 218),
			Enum.Material.SmoothPlastic,
			propsFolder,
			false,
			0.25
		)
		mini.Shape = Enum.PartType.Ball
		table.insert(miniBlimpRefs, mini)
	end

	-- FP5 item 157: glowing DEMOLITION BLIMP above the hub; its LED
	-- banner names the current Server King (updateDemolitionBlimp).
	blimpBaseCF = CFrame.new(0, 58, -30)
	local blimpBase = blimpBaseCF :: CFrame
	local blimpModel = Instance.new("Model")
	blimpModel.Name = "DemolitionBlimp"
	blimpModel.Parent = propsFolder
	blimpModelRef = blimpModel
	local blimpBody = makeHubPart(
		"BlimpBody",
		Vector3.new(13, 3.6, 3.6),
		blimpBase * CFrame.new(0, 0, 0),
		Color3.fromRGB(232, 54, 68),
		Enum.Material.SmoothPlastic,
		blimpModel,
		false
	)
	blimpBody.Shape = Enum.PartType.Ball
	makeHubPart(
		"BlimpStripe",
		Vector3.new(13.2, 0.8, 3.8),
		blimpBase * CFrame.new(0, -0.5, 0),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		blimpModel,
		false
	)
	for _, finDY in { -1.4, 1.4 } do
		makeHubPart(
			"BlimpFin",
			Vector3.new(2.2, 2.6, 0.4),
			blimpBase * CFrame.new(6.2, finDY, 0),
			Color3.fromRGB(178, 34, 52),
			Enum.Material.SmoothPlastic,
			blimpModel,
			false
		)
	end
	makeHubPart(
		"BlimpGondola",
		Vector3.new(4, 1.2, 1.8),
		blimpBase * CFrame.new(0, -2.2, 0),
		Color3.fromRGB(52, 58, 72),
		Enum.Material.Metal,
		blimpModel,
		false
	)
	local blimpBanner = makeHubPart(
		"BlimpLedBanner",
		Vector3.new(9, 1.7, 0.3),
		blimpBase * CFrame.new(0, 0.4, 1.9),
		Color3.fromRGB(16, 20, 34),
		Enum.Material.SmoothPlastic,
		blimpModel,
		false
	)
	blimpBannerBodyRef = makeSurfaceBoard(
		blimpBanner,
		Enum.NormalId.Front,
		"DEMOLITION BLIMP",
		HubLayout.blimpBannerText(nil),
		Color3.fromRGB(255, 224, 120),
		160
	)
	blimpModel.PrimaryPart = blimpBody

	-- FP5 item 169: hydraulic steam puffs at the pad gantries +
	-- blinking runway lights along the overlook / pad-row edges.
	local steamRefs: { ParticleEmitter } = {}
	for padIdx = 1, HubLayout.PAD_COUNT do
		local padPos = HubLayout.padPosition(padIdx)
		local steamHost = makeHubPart(
			"PadSteamVent_" .. tostring(padIdx),
			Vector3.new(1.2, 1.6, 1.2),
			CFrame.new(padPos.x - 4.6, 0.8, padPos.z - 3.6),
			Color3.fromRGB(82, 92, 108),
			Enum.Material.Metal,
			propsFolder,
			false
		)
		local steam = Instance.new("ParticleEmitter")
		steam.Name = "HydraulicSteam"
		steam.Color = ColorSequence.new(Color3.fromRGB(238, 242, 248))
		steam.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.8),
			NumberSequenceKeypoint.new(1, 2.6),
		})
		steam.Lifetime = NumberRange.new(0.8, 1.5)
		steam.Rate = 7
		steam.Speed = NumberRange.new(2, 4)
		steam.Parent = steamHost
		table.insert(steamRefs, steam)
	end
	local runwayLightRefs: { BasePart } = {}
	for lx = -48, 48, 8 do
		local rl = makeHubPart(
			"RunwayLightOverlook",
			Vector3.new(0.7, 0.7, 0.7),
			CFrame.new(lx, 0.9, -50.9),
			Color3.fromRGB(56, 208, 255),
			Enum.Material.Neon,
			propsFolder,
			false
		)
		rl.Shape = Enum.PartType.Ball
		table.insert(runwayLightRefs, rl)
	end
	for lz = -36, 36, 9 do
		local rl2 = makeHubPart(
			"RunwayLightPadRow",
			Vector3.new(0.7, 0.7, 0.7),
			CFrame.new(-62.5, 0.9, lz),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Neon,
			propsFolder,
			false
		)
		rl2.Shape = Enum.PartType.Ball
		table.insert(runwayLightRefs, rl2)
	end

	-- Row 154: perimeter guardrails + fencing so nobody walks off the edge.
	local fx0, fx1 = HubLayout.FENCE_MIN_X, HubLayout.FENCE_MAX_X
	local fz0, fz1 = HubLayout.FENCE_MIN_Z, HubLayout.FENCE_MAX_Z
	local railCol = Color3.fromRGB(150, 158, 172)
	for _, railY in { 1.2, 2.7 } do
		makeHubPart(
			"FenceRailN",
			Vector3.new(fx1 - fx0, 0.35, 0.35),
			CFrame.new(0, railY, fz0),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			true
		)
		makeHubPart(
			"FenceRailS",
			Vector3.new(fx1 - fx0, 0.35, 0.35),
			CFrame.new(0, railY, fz1),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			true
		)
		makeHubPart(
			"FenceRailW",
			Vector3.new(0.35, 0.35, fz1 - fz0),
			CFrame.new(fx0, railY, (fz0 + fz1) * 0.5),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			true
		)
		makeHubPart(
			"FenceRailE",
			Vector3.new(0.35, 0.35, fz1 - fz0),
			CFrame.new(fx1, railY, (fz0 + fz1) * 0.5),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			true
		)
	end
	makeHubPart(
		"FenceMeshN",
		Vector3.new(fx1 - fx0, 2.4, 0.12),
		CFrame.new(0, 1.9, fz0),
		Color3.fromRGB(140, 150, 166),
		Enum.Material.SmoothPlastic,
		propsFolder,
		false,
		0.8
	)
	makeHubPart(
		"FenceMeshS",
		Vector3.new(fx1 - fx0, 2.4, 0.12),
		CFrame.new(0, 1.9, fz1),
		Color3.fromRGB(140, 150, 166),
		Enum.Material.SmoothPlastic,
		propsFolder,
		false,
		0.8
	)
	makeHubPart(
		"FenceMeshW",
		Vector3.new(0.12, 2.4, fz1 - fz0),
		CFrame.new(fx0, 1.9, (fz0 + fz1) * 0.5),
		Color3.fromRGB(140, 150, 166),
		Enum.Material.SmoothPlastic,
		propsFolder,
		false,
		0.8
	)
	makeHubPart(
		"FenceMeshE",
		Vector3.new(0.12, 2.4, fz1 - fz0),
		CFrame.new(fx1, 1.9, (fz0 + fz1) * 0.5),
		Color3.fromRGB(140, 150, 166),
		Enum.Material.SmoothPlastic,
		propsFolder,
		false,
		0.8
	)
	for px = fx0, fx1, HubLayout.FENCE_POST_SPACING_STUDS do
		makeHubPart(
			"FencePost",
			Vector3.new(0.45, 3.4, 0.45),
			CFrame.new(px, 1.7, fz0),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			false
		)
		makeHubPart(
			"FencePost",
			Vector3.new(0.45, 3.4, 0.45),
			CFrame.new(px, 1.7, fz1),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			false
		)
	end
	for pz = fz0 + 8, fz1 - 8, HubLayout.FENCE_POST_SPACING_STUDS do
		makeHubPart(
			"FencePost",
			Vector3.new(0.45, 3.4, 0.45),
			CFrame.new(fx0, 1.7, pz),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			false
		)
		makeHubPart(
			"FencePost",
			Vector3.new(0.45, 3.4, 0.45),
			CFrame.new(fx1, 1.7, pz),
			railCol,
			Enum.Material.Metal,
			propsFolder,
			false
		)
	end

	-- Row 145: ambient non-colliding props (fuel truck, toolbox, radar,
	-- cones, tires, floodlights) and pines beyond the fence on the apron.
	makeHubPart(
		"FuelTruckCab",
		Vector3.new(5.5, 4.2, 4.2),
		CFrame.new(-36, 2.8, 26),
		Color3.fromRGB(246, 118, 24),
		Enum.Material.SmoothPlastic,
		propsFolder,
		true
	)
	local tankCyl = makeHubPart(
		"FuelTruckTank",
		Vector3.new(4.2, 9.5, 4.2),
		CFrame.new(-28.8, 3.2, 26) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(240, 242, 248),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	tankCyl.Shape = Enum.PartType.Cylinder
	makeHubPart(
		"Toolbox",
		Vector3.new(3, 1.6, 1.6),
		CFrame.new(-42, 0.8, 26),
		Color3.fromRGB(214, 48, 38),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	makeHubPart(
		"ToolboxHandle",
		Vector3.new(2, 0.4, 0.4),
		CFrame.new(-42, 1.85, 26),
		Color3.fromRGB(52, 58, 72),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	makeHubPart(
		"RadarDishPost",
		Vector3.new(1.4, 4, 1.4),
		CFrame.new(34, 2, -46),
		Color3.fromRGB(82, 92, 108),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	local dish = makeHubPart(
		"RadarDish",
		Vector3.new(5, 5, 1.2),
		CFrame.new(34, 5.4, -46.4) * CFrame.Angles(math.rad(-42), 0, 0),
		Color3.fromRGB(226, 234, 244),
		Enum.Material.Metal,
		propsFolder,
		false
	)
	dish.Shape = Enum.PartType.Ball
	for coneIdx, conePos in
		{
			Vector3.new(-18, 1.3, 14),
			Vector3.new(-15, 1.3, 14),
			Vector3.new(18, 1.3, 14),
			Vector3.new(21, 1.3, 14),
		}
	do
		makeHubPart(
			"CautionCone_" .. tostring(coneIdx),
			Vector3.new(1.2, 1.8, 1.2),
			CFrame.new(conePos),
			Color3.fromRGB(246, 118, 24),
			Enum.Material.SmoothPlastic,
			propsFolder,
			false
		)
	end
	for tIdx = 0, 2 do
		local tire = makeHubPart(
			"StackedTire_" .. tostring(tIdx),
			Vector3.new(1.0, 2.6, 2.6),
			CFrame.new(-20, 1.1 + tIdx * 0.95, 17) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(36, 38, 44),
			Enum.Material.Rubber,
			propsFolder,
			true
		)
		tire.Shape = Enum.PartType.Cylinder
	end
	for _, flPos in
		{
			Vector3.new(-38, 11, -38),
			Vector3.new(38, 11, -38),
			Vector3.new(-38, 11, 26),
			Vector3.new(38, 11, 26),
		}
	do
		makeHubPart(
			"FloodlightPole",
			Vector3.new(1.0, 22, 1.0),
			CFrame.new(flPos),
			Color3.fromRGB(82, 90, 104),
			Enum.Material.Metal,
			propsFolder,
			true
		)
		makeHubPart(
			"FloodlightHead",
			Vector3.new(3.6, 1.6, 1.4),
			CFrame.new(flPos + Vector3.new(0, 11.2, 0)),
			Color3.fromRGB(255, 248, 224),
			Enum.Material.Neon,
			propsFolder,
			false
		)
	end
	local treeSpots: { { number } } = {
		{ -98, -40 },
		{ -98, -10 },
		{ -98, 20 },
		{ 98, -30 },
		{ 98, 5 },
		{ 98, 35 },
		{ -60, -64 },
		{ 0, -66 },
		{ 60, -64 },
		{ -40, 84 },
		{ 40, 84 },
	}
	for _, treeSpot in treeSpots do
		local tx, tz = treeSpot[1], treeSpot[2]
		makeHubPart(
			"PineTreeTrunk",
			Vector3.new(1.1, 5, 1.1),
			CFrame.new(tx, 1.4, tz),
			Color3.fromRGB(112, 76, 44),
			Enum.Material.Wood,
			propsFolder,
			false
		)
		local canopy1 = makeHubPart(
			"PineTreeTop",
			Vector3.new(7, 7, 7),
			CFrame.new(tx, 7.5, tz),
			Color3.fromRGB(56, 124, 64),
			Enum.Material.Grass,
			propsFolder,
			false
		)
		canopy1.Shape = Enum.PartType.Ball
		local canopy2 = makeHubPart(
			"PineTreeTop",
			Vector3.new(5.2, 5.2, 5.2),
			CFrame.new(tx, 11, tz),
			Color3.fromRGB(66, 138, 72),
			Enum.Material.Grass,
			propsFolder,
			false
		)
		canopy2.Shape = Enum.PartType.Ball
		local canopy3 = makeHubPart(
			"PineTreeTop",
			Vector3.new(3.4, 3.4, 3.4),
			CFrame.new(tx, 14, tz),
			Color3.fromRGB(76, 152, 80),
			Enum.Material.Grass,
			propsFolder,
			false
		)
		canopy3.Shape = Enum.PartType.Ball
	end

	-- Ambient motion (rows 147/158): spin the RACE hologram and pulse the
	-- daily chest "!" while any unclaimed daily reward is outstanding.
	task.spawn(function()
		local t = 0
		while true do
			task.wait(0.05)
			t += 0.05
			local holo = raceHologramRef
			if holo ~= nil and holo.Parent ~= nil then
				holo.CFrame = CFrame.new(holo.Position) * CFrame.Angles(0, t * 1.4, 0)
			end
			local pulse = 0.5 + 0.5 * math.sin(t * 5)
			for _, part in dailyExclaimRefs do
				if dailyChestReadyAny then
					part.Transparency = 0.55 - 0.45 * pulse
				else
					part.Transparency = 1
				end
			end
			-- FP5 items 152/156/157/169/170: dummy spring, drifting
			-- clouds, circling birds/mini-blimps, DEMOLITION BLIMP bob,
			-- ticker scroll, steam puffs, runway chase lights.
			if dummyPivotBaseCF ~= nil and dummyModel.Parent ~= nil then
				local tilt = HubLayout.dummyTiltDegAt(os.clock() - dummyBoopClock)
				dummyModel:PivotTo(
					(dummyPivotBaseCF :: CFrame) * CFrame.Angles(math.rad(tilt), 0, 0)
				)
			end
			for cloudIdx, cloudPart in cloudRefs do
				local cp = HubLayout.cloudPositionAt(t, cloudIdx)
				cloudPart.CFrame = CFrame.new(cp.x, HubLayout.cloudHeightAt(cloudIdx), cp.z)
			end
			for birdIdx, birdPart in birdRefs do
				local bo = HubLayout.birdOrbitAt(t, birdIdx)
				birdPart.CFrame = CFrame.new(bo.x, bo.y, bo.z)
			end
			for miniIdx, miniPart in miniBlimpRefs do
				local mo = HubLayout.birdOrbitAt(t, miniIdx + 10)
				miniPart.CFrame = CFrame.new(mo.x, mo.y + 14, mo.z - 18)
			end
			if blimpModelRef ~= nil and blimpBaseCF ~= nil and blimpModelRef.Parent ~= nil then
				blimpModelRef:PivotTo(
					(blimpBaseCF :: CFrame)
						* CFrame.new(HubLayout.blimpDriftXAt(t), HubLayout.blimpBobYAt(t), 0)
						* CFrame.Angles(0, math.sin(t * 0.05) * 0.2, 0)
				)
			end
			if tickerLabelRef ~= nil and tickerLabelRef.Parent ~= nil then
				local tickOffset = HubLayout.tickerOffsetAt(t, tickerTextWidthStuds)
				tickerLabelRef.Position = UDim2.fromOffset(-tickOffset, 0)
			end
			for steamIdx, emitter in steamRefs do
				emitter.Enabled = HubLayout.steamPuffActiveAt(t, steamIdx)
			end
			for lightIdx, lightPart in runwayLightRefs do
				lightPart.Transparency = if HubLayout.runwayLightOnAt(t, lightIdx)
					then 0.05
					else 0.8
			end
		end
	end)
	HubBuilder.setSeasonalPreset("default")
end

-- Updates Top-3 Podium with actual 3D Roblox avatars & evolved rockets + Leaderboard Boards (Rows 16, 31, 32)
function HubBuilder.updateLeaderboardPlaza(entries: { PodiumEntry })
	local hub = Workspace:FindFirstChild("Hub")
	local plaza = if hub ~= nil then hub:FindFirstChild("LeaderboardPlaza") else nil
	if plaza == nil then
		return
	end

	local byDist = table.clone(entries)
	table.sort(byDist, function(a, b)
		return a.bestDistance > b.bestDistance
	end)
	local byScore = table.clone(entries)
	table.sort(byScore, function(a, b)
		return a.bestScore > b.bestScore
	end)
	local byCotD = table.clone(entries)
	table.sort(byCotD, function(a, b)
		return a.cotdDistance > b.cotdDistance
	end)
	-- Item 148: the plaza board ranks this week's race wins (Monday reset).
	local byWins = table.clone(entries)
	table.sort(byWins, function(a, b)
		local aw = a.weeklyRaceWins or 0
		local bw = b.weeklyRaceWins or 0
		if aw ~= bw then
			return aw > bw
		end
		return b.name > a.name
	end)

	local function formatTop3(list: { PodiumEntry }, getVal: (PodiumEntry) -> string): string
		local lines: { string } = {}
		for i = 1, math.min(3, #list) do
			table.insert(lines, string.format("#%d %s — %s", i, list[i].name, getVal(list[i])))
		end
		if #lines == 0 then
			return "Fly to claim #1!"
		end
		return table.concat(lines, "\n")
	end

	local function setBoard(name: string, text: string)
		local b = plaza:FindFirstChild(name)
		local sg = if b ~= nil then b:FindFirstChild("BoardGui_Back") else nil
		local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
		local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
		if body ~= nil and body:IsA("TextLabel") then
			body.Text = text
		end
	end

	setBoard(
		"Board_BestDistance",
		formatTop3(byDist, function(e)
			return tostring(math.floor(e.bestDistance)) .. "m"
		end)
	)
	setBoard(
		"Board_BestScore",
		formatTop3(byScore, function(e)
			return tostring(math.floor(e.bestScore)) .. " pts"
		end)
	)
	setBoard(
		"Board_CotD",
		formatTop3(byCotD, function(e)
			return tostring(math.floor(e.cotdDistance)) .. "m"
		end)
	)
	setBoard(
		"Board_RaceWins",
		formatTop3(byWins, function(e)
			return tostring(math.floor(e.weeklyRaceWins or 0)) .. " wins"
		end)
	)

	-- Place Top-3 player avatars (real DisplayName, never debug "PodiumAvatar")
	-- & evolved rockets (rows 126/127): occupied ranks pose the player's
	-- actual avatar under the spotlight; empty ranks hold a holographic
	-- trophy instead of a blank step.
	for rank = 1, 3 do
		local pod = plaza:FindFirstChild("Podium_" .. tostring(rank))
		if pod ~= nil and pod:IsA("BasePart") then
			local entry = byDist[rank]
			local sg = pod:FindFirstChild("BoardGui_Back")
			local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
			local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
			if body ~= nil and body:IsA("TextLabel") then
				body.Text = if entry ~= nil
					then string.format("%s\n%dm", entry.name, math.floor(entry.bestDistance))
					else "OPEN SLOT"
			end

			local oldRocket = pod:FindFirstChild("RocketDisplay")
			if oldRocket ~= nil then
				oldRocket:Destroy()
			end
			for _, child in pod:GetChildren() do
				if
					child:GetAttribute("IsPodiumRig") == true
					or child.Name == "PodiumAvatar"
					or child.Name == "PodiumTrophy"
				then
					child:Destroy()
				end
			end

			local topCF = pod.CFrame * CFrame.new(0, pod.Size.Y * 0.5 + 0.45, 0)
			if entry ~= nil then
				if entry.trackLevels ~= nil then
					FieldBuilder.buildRocketMorphModel(
						pod,
						topCF * CFrame.new(1.8, 0.2, 0),
						entry.trackLevels,
						entry.equippedSkin or "",
						entry.condemnLevel or 0
					)
				end
				if entry.userId > 0 then
					task.spawn(function()
						local ok, rig = pcall(function()
							return Players:CreateHumanoidModelFromUserId(entry.userId)
						end)
						if ok and rig ~= nil and pod.Parent ~= nil then
							rig.Name = entry.name
							rig:SetAttribute("IsPodiumRig", true)
							local hum = rig:FindFirstChildOfClass("Humanoid")
							if hum ~= nil then
								hum.DisplayName = entry.name
								hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
							end
							-- Row 126: triumphant arms-up champion pose.
							for _, d in rig:GetDescendants() do
								if d:IsA("BasePart") then
									d.Anchored = true
									d.CanCollide = false
								end
								if
									d:IsA("Motor6D")
									and (d.Name == "LeftShoulder" or d.Name == "RightShoulder")
								then
									local splay = if d.Name == "LeftShoulder"
										then math.rad(28)
										else math.rad(-28)
									d.Transform = CFrame.Angles(math.rad(-155), 0, splay)
								end
							end
							rig:PivotTo(topCF * CFrame.new(-1.5, 3.0, 0))
							rig.Parent = pod
						end
					end)
				end
			else
				-- Row 127: holographic trophy for an unclaimed step.
				local trophy = Instance.new("Model")
				trophy.Name = "PodiumTrophy"
				trophy:SetAttribute("IsPodiumTrophy", true)
				trophy.Parent = pod
				local goldHolo = Color3.fromRGB(252, 212, 44)
				local cup = makeHubPart(
					"TrophyCup",
					Vector3.new(2.6, 2.2, 2.6),
					topCF * CFrame.new(0, 2.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
					goldHolo,
					Enum.Material.Neon,
					trophy,
					false,
					0.35
				)
				cup.Shape = Enum.PartType.Cylinder
				makeHubPart(
					"TrophyStem",
					Vector3.new(0.7, 1.2, 0.7),
					topCF * CFrame.new(0, 1.0, 0),
					goldHolo,
					Enum.Material.Neon,
					trophy,
					false,
					0.35
				)
				makeHubPart(
					"TrophyBase",
					Vector3.new(2.2, 0.5, 2.2),
					topCF * CFrame.new(0, 0.3, 0),
					goldHolo,
					Enum.Material.Neon,
					trophy,
					false,
					0.35
				)
				trophy.PrimaryPart = cup
			end
		end
	end
end

-- Modeled metallic gold Server King crown positioned cleanly above hair/hat (v2.3 Row 17)
-- Row 128/157: properly sized gold crown hovering 1.2 studs above the
-- Server King's head (metal, never a blinding neon block), a slim king
-- tag above it, and a clean CONDEMN LV badge when prestiged.
function HubBuilder.updateServerKingCrown(
	kingUserId: number?,
	condemnByUserId: { [number]: number }?
)
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local head = if char ~= nil then char:FindFirstChild("Head") else nil
		if head ~= nil and head:IsA("BasePart") then
			local headPart = head :: BasePart
			local existingCrown = headPart:FindFirstChild("ServerKingCrown")
			local existingTag = headPart:FindFirstChild("ServerKingTag")
			local existingCondemnTag = headPart:FindFirstChild("CondemnTag")
			local condemnLevel = 0
			if condemnByUserId ~= nil then
				condemnLevel = math.floor(condemnByUserId[plr.UserId] or 0)
			end
			local crownOffsetY = HubLayout.crownBandCenterOffsetY(headPart.Size.Y)
			if kingUserId ~= nil and plr.UserId == kingUserId then
				if existingCrown == nil then
					local crownModel = Instance.new("Model")
					crownModel.Name = "ServerKingCrown"
					crownModel.Parent = headPart
					local band = Instance.new("Part")
					band.Name = "CrownBand"
					band.Anchored = false
					band.CanCollide = false
					band.CanQuery = false
					band.CastShadow = false
					band.Massless = true
					band.Size = Vector3.new(headPart.Size.X * 1.18, 0.3, headPart.Size.Z * 1.18)
					band.Color = Color3.fromRGB(232, 184, 42)
					band.Material = Enum.Material.Metal
					band.CFrame = headPart.CFrame * CFrame.new(0, crownOffsetY, 0)
					band.Parent = crownModel
					local w0 = Instance.new("WeldConstraint")
					w0.Part0 = headPart
					w0.Part1 = band
					w0.Parent = band
					local spikeOffsets = {
						Vector3.new(0, 0.32, -0.45 * headPart.Size.Z),
						Vector3.new(0, 0.32, 0.45 * headPart.Size.Z),
						Vector3.new(-0.45 * headPart.Size.X, 0.32, 0),
						Vector3.new(0.45 * headPart.Size.X, 0.32, 0),
					}
					for idx, off in spikeOffsets do
						local spike = Instance.new("Part")
						spike.Name = "CrownPoint_" .. tostring(idx)
						spike.Anchored = false
						spike.CanCollide = false
						spike.CanQuery = false
						spike.CastShadow = false
						spike.Massless = true
						spike.Size = Vector3.new(0.22, 0.45, 0.22)
						spike.Color = Color3.fromRGB(246, 202, 58)
						spike.Material = Enum.Material.Metal
						spike.CFrame = band.CFrame * CFrame.new(off)
						spike.Parent = crownModel
						local sw = Instance.new("WeldConstraint")
						sw.Part0 = band
						sw.Part1 = spike
						sw.Parent = spike
					end
				end
				local kingOffsetY = HubLayout.kingTagOffsetY(headPart.Size.Y, condemnLevel > 0)
				if existingTag == nil then
					local bb = Instance.new("BillboardGui")
					bb.Name = "ServerKingTag"
					bb.Size = UDim2.fromOffset(128, 24)
					bb.StudsOffset = Vector3.new(0, kingOffsetY, 0)
					bb.AlwaysOnTop = false
					bb.MaxDistance = 48
					bb.Parent = headPart
					local lbl = Instance.new("TextLabel")
					lbl.Size = UDim2.fromScale(1, 1)
					lbl.BackgroundColor3 = Color3.fromRGB(92, 58, 10)
					lbl.BackgroundTransparency = 0.18
					lbl.Font = Enum.Font.FredokaOne
					lbl.Text = HubLayout.KING_TAG_TEXT
					lbl.TextColor3 = Color3.fromRGB(252, 212, 44)
					lbl.TextScaled = true
					lbl.Parent = bb
					local c = Instance.new("UICorner")
					c.CornerRadius = UDim.new(0, 8)
					c.Parent = lbl
				elseif existingTag:IsA("BillboardGui") then
					existingTag.StudsOffset = Vector3.new(0, kingOffsetY, 0)
				end
			else
				if existingCrown ~= nil then
					existingCrown:Destroy()
				end
				if existingTag ~= nil then
					existingTag:Destroy()
				end
			end
			if condemnLevel > 0 then
				if existingCondemnTag == nil then
					local bb2 = Instance.new("BillboardGui")
					bb2.Name = "CondemnTag"
					bb2.Size = UDim2.fromOffset(118, 22)
					bb2.StudsOffset =
						Vector3.new(0, HubLayout.condemnTagOffsetY(headPart.Size.Y), 0)
					bb2.AlwaysOnTop = false
					bb2.MaxDistance = 48
					bb2.Parent = headPart
					local lbl2 = Instance.new("TextLabel")
					lbl2.Size = UDim2.fromScale(1, 1)
					lbl2.BackgroundColor3 = Color3.fromRGB(58, 26, 92)
					lbl2.BackgroundTransparency = 0.18
					lbl2.Font = Enum.Font.FredokaOne
					lbl2.Text = HubLayout.condemnTagText(condemnLevel)
					lbl2.TextColor3 = Color3.fromRGB(212, 172, 255)
					lbl2.TextScaled = true
					lbl2.Parent = bb2
					local c2 = Instance.new("UICorner")
					c2.CornerRadius = UDim.new(0, 8)
					c2.Parent = lbl2
				else
					local lvlLbl = existingCondemnTag:FindFirstChildOfClass("TextLabel")
					if lvlLbl ~= nil then
						lvlLbl.Text = HubLayout.condemnTagText(condemnLevel)
					end
				end
			elseif existingCondemnTag ~= nil then
				existingCondemnTag:Destroy()
			end
		end
	end
end

-- Celebratory gold sparkles/fireworks in the 3D Hub when 2x Server Frenzy activates (v2.3 Rows 43, 241)
function HubBuilder.triggerFrenzyCelebration()
	local hub = Workspace:FindFirstChild("Hub")
	if hub == nil then
		return
	end
	for _, pos in { Vector3.new(-12, 22, -20), Vector3.new(0, 26, -24), Vector3.new(12, 22, -20) } do
		local host = makeHubPart(
			"FrenzyFirework",
			Vector3.new(1, 1, 1),
			CFrame.new(pos),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Neon,
			hub,
			false,
			1
		)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 150)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(252, 200, 32)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 92, 248)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.4),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		pe.Lifetime = NumberRange.new(1.0, 1.8)
		pe.Speed = NumberRange.new(18, 36)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 0.8
		pe.Enabled = false
		pe.Parent = host
		pe:Emit(48)
		local confetti = Instance.new("ParticleEmitter")
		confetti.Name = "FrenzyConfetti"
		confetti.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 150)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(252, 212, 44)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(56, 208, 255)),
		})
		confetti.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 0.35),
		})
		confetti.Lifetime = NumberRange.new(1.2, 2.2)
		confetti.Speed = NumberRange.new(10, 22)
		confetti.Acceleration = Vector3.new(0, -16, 0)
		confetti.Rate = 0
		confetti.Parent = host
		confetti:Emit(70)
		Debris:AddItem(host, 2.5)
	end
end

function HubBuilder.updateCoopMeter(progress: number, goal: number, frenzyActive: boolean)
	local towerLit = HubLayout.coopTowerLitSegments(progress, goal, frenzyActive)
	for idx, part in coopTowerRefs do
		if towerLit >= idx then
			part.Color = if frenzyActive
				then Color3.fromRGB(252, 212, 44)
				else Color3.fromRGB(52, 232, 140)
			part.Material = Enum.Material.Neon
			part.Transparency = 0.08
		else
			part.Color = Color3.fromRGB(40, 44, 52)
			part.Transparency = 0.55
		end
	end
	if coopTowerBodyRef ~= nil and coopTowerBodyRef.Parent ~= nil and not frenzyActive then
		coopTowerBodyRef.Text = HubLayout.coopTowerText(progress, goal)
	end
	local lit = HubLayout.coopLitSegments(progress, goal, frenzyActive)
	for idx, part in jumboLightBarRefs do
		local segIndex = ((idx - 1) % HubLayout.LIGHT_BAR_SEGMENTS) + 1
		if lit >= segIndex then
			part.Color = if frenzyActive
				then Color3.fromRGB(252, 212, 44)
				else Color3.fromRGB(52, 232, 140)
			part.Material = Enum.Material.Neon
			part.Transparency = 0.08
		else
			part.Color = Color3.fromRGB(40, 44, 52)
			part.Transparency = 0.55
		end
	end
end

function HubBuilder.updateJumbotron(
	flyers: { { name: string, distance: number, chainMultiplier: number } },
	serverKingName: string?,
	serverBestDist: number?,
	recentRuns: { any }?
)
	if tickerLabelRef ~= nil and tickerLabelRef.Parent ~= nil and recentRuns ~= nil then
		local tickerText = HubLayout.recentRunsTickerText(recentRuns)
		tickerLabelRef.Text = tickerText
		tickerTextWidthStuds = math.max(20, #tickerText * 0.85)
	end
	local hub = Workspace:FindFirstChild("Hub")
	local jumbo = if hub ~= nil then hub:FindFirstChild("HubJumbotron") else nil
	local sg = if jumbo ~= nil then jumbo:FindFirstChild("BoardGui_Back") else nil
	local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
	local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
	local header = if frame ~= nil then frame:FindFirstChild("Header") else nil
	if body ~= nil and body:IsA("TextLabel") then
		local headLbl: TextLabel? = if header ~= nil and header:IsA("TextLabel")
			then header
			else nil
		if #flyers == 0 then
			-- Row 140: cycle clean full-screen slides while nobody flies.
			local now = os.clock()
			if (now - lastJumbotronCycleAt) >= 6.0 then
				lastJumbotronCycleAt = now
				jumbotronCycleIdx = (jumbotronCycleIdx % 3) + 1
			end
			if jumbotronCycleIdx == 1 then
				if headLbl ~= nil then
					headLbl.Text = "TODAY'S TOP RUN"
				end
				local kingStr = if serverKingName ~= nil and serverKingName ~= ""
					then string.format("%s\n%dm", serverKingName, math.floor(serverBestDist or 0))
					else "No flights yet\nBe the first!"
				body.Text = kingStr
			elseif jumbotronCycleIdx == 2 then
				if headLbl ~= nil then
					headLbl.Text = "SERVER RECORDS"
				end
				local recStr = if serverKingName ~= nil and serverKingName ~= ""
					then string.format(
						"KING %s\n%dm",
						serverKingName,
						math.floor(serverBestDist or 0)
					)
					else "Unclaimed — Fly now!"
				body.Text = recStr
			else
				if headLbl ~= nil then
					headLbl.Text = "TIP OF THE DAY"
				end
				body.Text = "TIP: RIDE UPDRAFTS\nTO SAVE FUEL!"
			end
		else
			if headLbl ~= nil then
				headLbl.Text = "DEMOLITION JUMBOTRON"
			end
			local lines: { string } = {}
			for i = 1, math.min(5, #flyers) do
				local f = flyers[i]
				table.insert(
					lines,
					string.format(
						"%s — %dm (%dx CHAIN)",
						f.name,
						math.floor(f.distance),
						f.chainMultiplier
					)
				)
			end
			body.Text = table.concat(lines, "\n")
		end
	end
end

function HubBuilder.updatePedestalCountdown()
	local hub = Workspace:FindFirstChild("Hub")
	local pedFolder = if hub ~= nil then hub:FindFirstChild("CosmeticPedestals") else nil
	local sign = if pedFolder ~= nil then pedFolder:FindFirstChild("PedestalBanner") else nil
	local sg = if sign ~= nil then sign:FindFirstChild("BoardGui_Left") else nil
	local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
	local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
	if body ~= nil and body:IsA("TextLabel") then
		local now = os.time()
		local rem = 86400 - (now % 86400)
		local hrs = math.floor(rem / 3600)
		local mins = math.floor((rem % 3600) / 60)
		local secs = rem % 60
		body.Text = string.format("ROTATES IN %02d:%02d:%02d", hrs, mins, secs)
	end
end

-- FP4 row 70: live Race Pad status from the lobby queue (lights the pad and
-- shows "N/TARGET PLAYERS READY (STARTING IN Ns...)" with the bot backfill
-- state). Short lines keep the sign unclipped (row 71).
function HubBuilder.updateRacePad(status: { [string]: any })
	local border = racePadBorderRef
	local sign = racePadSignRef
	if border == nil or sign == nil then
		return
	end
	local queued = if type(status.queuedCount) == "number"
		then math.floor(status.queuedCount :: number)
		else 0
	local target = if type(status.targetCount) == "number"
		then math.max(1, math.floor(status.targetCount :: number))
		else 4
	local secondsLeft = if type(status.secondsLeft) == "number"
		then math.floor(status.secondsLeft :: number)
		else 15
	local backfillOn = status.autoBackfill == true
	for slotIdx, tile in raceSlotRefs do
		if queued >= slotIdx then
			tile.Color = Color3.fromRGB(34, 214, 112)
			tile.Material = Enum.Material.Neon
		else
			tile.Color = Color3.fromRGB(36, 44, 62)
			tile.Material = Enum.Material.SmoothPlastic
		end
	end
	if queued == 0 then
		border.Color = Color3.fromRGB(232, 54, 68)
		sign.Text = "FFA / 2v2\n0/" .. tostring(target) .. " READY"
	else
		border.Color = Color3.fromRGB(34, 214, 112)
		local tail = if backfillOn
			then "STARTING IN " .. tostring(secondsLeft) .. "s"
			else "WAITING..."
		sign.Text = string.format("%d/%d READY\n%s", queued, target, tail)
	end
end

-- Row 138: refresh the CotD arch sign with today's #1 distance.
function HubBuilder.updateCotDArchway(topDistance: number)
	if cotdArchBodyRef ~= nil then
		cotdArchBodyRef.Text = HubLayout.cotdArchBody(topDistance)
	end
end

-- Row 147: the chest "!" pulses only while a claim is outstanding.
function HubBuilder.setDailyChestReady(ready: boolean)
	dailyChestReadyAny = ready == true
end

-- Row 152: animated pad takeoff background event. The pad rocket blasts
-- upward on a smoke trail (HubLayout.takeoffHeightAt curve) while the
-- launcher's own instanced run starts without waiting on the animation.
function HubBuilder.triggerPadTakeoff(courseIndex: number)
	local hub = Workspace:FindFirstChild("Hub")
	local pads = if hub ~= nil then hub:FindFirstChild("RocketPads") else nil
	local pad = if pads ~= nil then pads:FindFirstChild("Pad_" .. tostring(courseIndex)) else nil
	if pad == nil or not pad:IsA("BasePart") then
		return
	end
	local model = pad:FindFirstChild("RocketDisplay")
	if model == nil then
		model = pad:FindFirstChild("HoloRocketDisplay")
	end
	if model == nil or not model:IsA("Model") then
		return
	end
	local rocketModel = model :: Model
	local origin = rocketModel:GetPivot()
	local primary = rocketModel.PrimaryPart
	if primary ~= nil then
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "TakeoffSmoke"
		smoke.Color = ColorSequence.new(Color3.fromRGB(235, 238, 244))
		smoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.2),
			NumberSequenceKeypoint.new(1, 3.2),
		})
		smoke.Lifetime = NumberRange.new(0.7, 1.3)
		smoke.Rate = 42
		smoke.Speed = NumberRange.new(6, 12)
		smoke.EmissionDirection = Enum.NormalId.Bottom
		smoke.Parent = primary
		local flame = Instance.new("ParticleEmitter")
		flame.Name = "TakeoffFlame"
		flame.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 236, 150)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(255, 140, 32)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 60, 16)),
		})
		flame.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.4),
			NumberSequenceKeypoint.new(1, 0.3),
		})
		flame.Lifetime = NumberRange.new(0.3, 0.6)
		flame.Rate = 36
		flame.Speed = NumberRange.new(8, 14)
		flame.EmissionDirection = Enum.NormalId.Bottom
		flame.Parent = primary
	end
	task.spawn(function()
		local elapsed = 0
		while HubLayout.TAKEOFF_DURATION_SECONDS > elapsed do
			task.wait(0.05)
			elapsed += 0.05
			if rocketModel.Parent == nil then
				return
			end
			local off = HubLayout.takeoffOffsetAt(elapsed)
			rocketModel:PivotTo(origin * CFrame.new(0, off.upStuds, -off.northStuds))
		end
		rocketModel:Destroy()
	end)
end

-- Row 136: clear a departed player's rocket and restage the holo rocket.
function HubBuilder.clearPadRocket(courseIndex: number)
	local hub = Workspace:FindFirstChild("Hub")
	local pads = if hub ~= nil then hub:FindFirstChild("RocketPads") else nil
	local pad = if pads ~= nil then pads:FindFirstChild("Pad_" .. tostring(courseIndex)) else nil
	if pad == nil or not pad:IsA("BasePart") then
		return
	end
	local padPart = pad :: BasePart
	local old = padPart:FindFirstChild("RocketDisplay")
	if old ~= nil then
		old:Destroy()
	end
	local oldBadge = padPart:FindFirstChild("PowerBadgePlaque")
	if oldBadge ~= nil then
		oldBadge:Destroy()
	end
	buildHoloPadRocket(padPart)
end

-- FP5 item 157: point the DEMOLITION BLIMP LED banner at the current
-- Server King (empty name reads KING: — until somebody sets a record).
function HubBuilder.updateDemolitionBlimp(kingName: string?)
	if blimpBannerBodyRef ~= nil and blimpBannerBodyRef.Parent ~= nil then
		blimpBannerBodyRef.Text = HubLayout.blimpBannerText(kingName)
	end
	if throneSignRef ~= nil and throneSignRef.Parent ~= nil then
		throneSignRef.Text = HubLayout.kingThroneText(kingName)
	end
end

-- FP5 item 154: the coop thermometer erupts (confetti + siren light)
-- the moment the server-wide 50,000 goal is hit.
function HubBuilder.triggerCoopEruption()
	local hub = Workspace:FindFirstChild("Hub")
	if hub == nil then
		return
	end
	local zone = HubLayout.ZONE_BY_ID["coopTower"]
	for idx, pos in
		{
			Vector3.new(zone.x, 26, zone.z),
			Vector3.new(zone.x - 4, 22, zone.z + 3),
			Vector3.new(zone.x + 4, 22, zone.z - 3),
		}
	do
		local host = makeHubPart(
			"CoopEruptionBurst_" .. tostring(idx),
			Vector3.new(1, 1, 1),
			CFrame.new(pos),
			Color3.fromRGB(52, 232, 140),
			Enum.Material.Neon,
			hub,
			false,
			1
		)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(180, 255, 210)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(52, 232, 140)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(252, 212, 44)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.3),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		pe.Lifetime = NumberRange.new(1.0, 1.9)
		pe.Speed = NumberRange.new(16, 32)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 0.9
		pe.Parent = host
		pe:Emit(55)
		local siren = Instance.new("PointLight")
		siren.Name = "CoopSirenLight"
		siren.Color = if idx % 2 == 0
			then Color3.fromRGB(255, 80, 80)
			else Color3.fromRGB(80, 160, 255)
		siren.Brightness = 2.5
		siren.Range = 30
		siren.Parent = host
		Debris:AddItem(host, 2.5)
	end
	local body = coopTowerBodyRef
	if body ~= nil and body.Parent ~= nil then
		body.Text = "GOAL SMASHED!\n2X FRENZY ACTIVE!"
	end
end

-- FP5 item 163: celebratory fireworks over a pilot's Launch Pad when
-- they return after a new Personal Best or a new Rocket Tier.
function HubBuilder.triggerPadCelebration(courseIndex: number)
	local hub = Workspace:FindFirstChild("Hub")
	if hub == nil then
		return
	end
	local padPos = HubLayout.padPosition(courseIndex)
	for idx, dy in { 16, 21 } do
		local host = makeHubPart(
			"PadCelebrationFirework_" .. tostring(idx),
			Vector3.new(1, 1, 1),
			CFrame.new(padPos.x, dy, padPos.z),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Neon,
			hub,
			false,
			1
		)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 150)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(252, 120, 44)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 92, 248)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.2),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		pe.Lifetime = NumberRange.new(0.9, 1.6)
		pe.Speed = NumberRange.new(14, 28)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 0.8
		pe.Parent = host
		pe:Emit(42)
		Debris:AddItem(host, 2.2)
	end
end

-- FP5 item 171: slam the CONDEMN plunger down with an explosion burst.
function HubBuilder.triggerCondemnSlam()
	local plunger = condemnPlungerRef
	if plunger == nil or plunger.Parent == nil or condemnPlungerBaseCF == nil then
		return
	end
	local origin = condemnPlungerBaseCF :: CFrame
	local hub = Workspace:FindFirstChild("Hub")
	if hub ~= nil then
		local zone = HubLayout.ZONE_BY_ID["condemnStation"]
		local host = makeHubPart(
			"CondemnSlamBurst",
			Vector3.new(1, 1, 1),
			CFrame.new(zone.x, 3.4, zone.z),
			Color3.fromRGB(212, 172, 255),
			Enum.Material.Neon,
			hub,
			false,
			1
		)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 160)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(252, 150, 44)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 92, 248)),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.6),
			NumberSequenceKeypoint.new(1, 0.3),
		})
		pe.Lifetime = NumberRange.new(0.7, 1.4)
		pe.Speed = NumberRange.new(12, 26)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.LightEmission = 0.9
		pe.Parent = host
		pe:Emit(64)
		Debris:AddItem(host, 2.0)
	end
	local plungerModel: Model = plunger
	task.spawn(function()
		local elapsed = 0
		while HubLayout.CONDEMN_SLAM_DURATION_SECONDS > elapsed do
			task.wait(0.05)
			elapsed += 0.05
			if plungerModel.Parent ~= nil then
				plungerModel:PivotTo(
					origin * CFrame.new(0, HubLayout.condemnPlungerOffsetAt(elapsed), 0)
				)
			end
		end
		if plungerModel.Parent ~= nil then
			plungerModel:PivotTo(origin)
		end
	end)
end

-- FP5 item 172: apply a seasonal preset (banner poles, bunting, sky
-- clock) so live-ops updates re-skin the hub in minutes.
function HubBuilder.setSeasonalPreset(presetId: string)
	local preset = HubLayout.seasonalPreset(presetId)
	local bannerCol = Color3.fromRGB(preset.bannerRgb[1], preset.bannerRgb[2], preset.bannerRgb[3])
	for _, banner in seasonalBannerRefs do
		banner.Color = bannerCol
	end
	local buntA = Color3.fromRGB(preset.buntingRgb[1], preset.buntingRgb[2], preset.buntingRgb[3])
	local buntB =
		Color3.fromRGB(preset.buntingAltRgb[1], preset.buntingAltRgb[2], preset.buntingAltRgb[3])
	for idx, bunt in seasonalBuntingRefs do
		bunt.Color = if idx % 2 == 0 then buntB else buntA
	end
	Lighting.ClockTime = preset.clockTime
end

return HubBuilder
