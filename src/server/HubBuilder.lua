--!strict
--[[
	HubBuilder — v2.3 Bright Sunlit 3D Social Hub Launch Complex (Rows 16, 17, 21, 26–38, 43, 45–47, 241).

	- Warm daytime lighting & sunlit outdoor demolition-yard / launch-complex atmosphere (Row 26).
	- Zero AlwaysOnTop BillboardGuis in Hub; all signs use physical SurfaceGuis with strict MaxDistance (Row 27).
	- Separated non-overlapping zones:
	  * Center-North: Tiered stone-and-gold Top-3 Podium & Leaderboard Plaza (Rows 16, 31, 32, 33).
	  * North Overlook: Canyon Overlook glass railing + semicircle of 3D concrete Launch Pads 01–10 with gantry arms & ProximityPrompts (Rows 28, 29, 34, 46).
	  * West: Physical glass-dome Cosmetic Pedestals #1–#4 with spinning 3D models + ROCKET GARAGE hangar archway (Rows 21, 37, 38).
	  * East: Glowing COURSE OF THE DAY archway + 3D RACE PAD queuing platform + steel-truss Jumbotron (Rows 30, 35, 36, 45).
	- Environmental storytelling props (fuel truck, stacked tires, cones, floodlight towers, fences) + painted floor guide lines (Rows 38, 47).
	- Modeled metallic gold Server King crown positioned cleanly above hair/hat (Row 17).
	- Celebratory Hub fireworks/sparkles on 2x Server Frenzy activation (Rows 43, 241).
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FieldBuilder = require(script.Parent.FieldBuilder)

local HubBuilder = {}

local hubBuilt = false
local racePadBorderRef: BasePart? = nil
local racePadSignRef: TextLabel? = nil
local jumbotronCycleIdx = 0
local lastJumbotronCycleAt = 0

export type PodiumEntry = {
	userId: number,
	name: string,
	bestDistance: number,
	bestScore: number,
	cotdDistance: number,
	racesWon: number,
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
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Parent = bg

	return body
end

local function applyDaytimeHubLighting()
	Lighting.ClockTime = 10.5
	Lighting.Brightness = 2.6
	Lighting.Ambient = Color3.fromRGB(128, 142, 164)
	Lighting.OutdoorAmbient = Color3.fromRGB(152, 168, 190)
	Lighting.FogEnd = 1800
	Lighting.GlobalShadows = true

	local atm = Lighting:FindFirstChild("CanyonAtmosphere")
	if atm == nil then
		local newAtm = Instance.new("Atmosphere")
		newAtm.Name = "CanyonAtmosphere"
		newAtm.Density = 0.26
		newAtm.Offset = 0.22
		newAtm.Color = Color3.fromRGB(196, 224, 252)
		newAtm.Decay = Color3.fromRGB(142, 178, 222)
		newAtm.Glare = 0.25
		newAtm.Haze = 1.4
		newAtm.Parent = Lighting
	end
end

local function buildPedestalCosmeticModel(parent: Instance, baseCF: CFrame, index: number)
	local model = Instance.new("Model")
	model.Name = "CosmeticPreview_" .. tostring(index)
	model.Parent = parent

	if index == 1 then
		-- Hazard Stripe Rocket Skin
		local body = makeHubPart(
			"Body",
			Vector3.new(1.3, 3.2, 1.3),
			baseCF * CFrame.new(0, 2.2, 0),
			Color3.fromRGB(245, 196, 24),
			Enum.Material.SmoothPlastic,
			model,
			false
		)
		makeHubPart(
			"Stripe1",
			Vector3.new(1.38, 0.55, 1.38),
			baseCF * CFrame.new(0, 2.6, 0),
			Color3.fromRGB(28, 30, 36),
			Enum.Material.SmoothPlastic,
			model,
			false
		)
		makeHubPart(
			"Stripe2",
			Vector3.new(1.38, 0.55, 1.38),
			baseCF * CFrame.new(0, 1.5, 0),
			Color3.fromRGB(28, 30, 36),
			Enum.Material.SmoothPlastic,
			model,
			false
		)
		makeHubPart(
			"Nose",
			Vector3.new(1.0, 1.1, 1.0),
			baseCF * CFrame.new(0, 4.2, 0),
			Color3.fromRGB(232, 54, 44),
			Enum.Material.Metal,
			model,
			false
		)
		model.PrimaryPart = body
	elseif index == 2 then
		-- Solid Gold Rocket Skin
		local body = makeHubPart(
			"Body",
			Vector3.new(1.4, 3.4, 1.4),
			baseCF * CFrame.new(0, 2.3, 0),
			Color3.fromRGB(252, 206, 44),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"FinL",
			Vector3.new(0.25, 1.4, 1.2),
			baseCF * CFrame.new(-0.9, 1.2, 0),
			Color3.fromRGB(232, 172, 24),
			Enum.Material.Metal,
			model,
			false
		)
		makeHubPart(
			"FinR",
			Vector3.new(0.25, 1.4, 1.2),
			baseCF * CFrame.new(0.9, 1.2, 0),
			Color3.fromRGB(232, 172, 24),
			Enum.Material.Metal,
			model,
			false
		)
		model.PrimaryPart = body
	elseif index == 3 then
		-- Flame Trail Emitter Orb
		local orb = makeHubPart(
			"FlameCore",
			Vector3.new(2.0, 2.0, 2.0),
			baseCF * CFrame.new(0, 2.6, 0),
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
	else
		-- Comic Shatter FX Starburst Crystal
		local crystal = makeHubPart(
			"ShatterCrystal",
			Vector3.new(1.8, 1.8, 1.8),
			baseCF * CFrame.new(0, 2.6, 0) * CFrame.Angles(math.rad(45), math.rad(30), math.rad(45)),
			Color3.fromRGB(56, 208, 255),
			Enum.Material.Neon,
			model,
			false
		)
		makeHubPart(
			"Ring",
			Vector3.new(2.6, 0.35, 2.6),
			baseCF * CFrame.new(0, 2.6, 0) * CFrame.Angles(math.rad(22), 0, math.rad(-18)),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Metal,
			model,
			false
		)
		model.PrimaryPart = crystal
	end
end

function HubBuilder.ensureSocialHub(
	onPromptCotD: (Player) -> (),
	onPromptRacePad: (Player) -> (),
	onPromptPedestal: (Player, number) -> (),
	onPromptLaunchPad: ((Player) -> ())?
)
	if hubBuilt then
		return
	end
	local hub = Workspace:FindFirstChild("Hub")
	if hub == nil then
		return
	end
	hubBuilt = true

	-- Bright warm sunlit outdoor demolition-yard lighting (v2.3 Row 26)
	applyDaytimeHubLighting()

	-- Remove any legacy AlwaysOnTop BillboardGuis from template Hub
	for _, desc in hub:GetDescendants() do
		if desc:IsA("BillboardGui") then
			desc:Destroy()
		end
	end

	-- Bright sunlit concrete tarmac plaza deck + surrounding green grass apron
	local deck = hub:FindFirstChild("HubDeck")
	if deck ~= nil and deck:IsA("BasePart") then
		deck.Color = Color3.fromRGB(162, 168, 176)
		deck.Material = Enum.Material.Concrete
	end

	local propsFolder = Instance.new("Folder")
	propsFolder.Name = "HubPropsAndArchitecture"
	propsFolder.Parent = hub

	-- Subtle painted floor guide lines connecting Spawn -> Garage -> Leaderboard -> Race Pad -> Launch Pads (Row 47)
	local guideLines = {
		{
			name = "Guide_ToLeaderboard",
			cf = CFrame.new(0, 0.56, -12),
			sz = Vector3.new(1.4, 0.08, 26),
			col = Color3.fromRGB(252, 206, 44),
		},
		{
			name = "Guide_ToGarage",
			cf = CFrame.new(-16, 0.56, 6),
			sz = Vector3.new(30, 0.08, 1.4),
			col = Color3.fromRGB(56, 189, 248),
		},
		{
			name = "Guide_ToRacePad",
			cf = CFrame.new(16, 0.56, 2),
			sz = Vector3.new(30, 0.08, 1.4),
			col = Color3.fromRGB(232, 68, 72),
		},
		{
			name = "Guide_ToOverlook",
			cf = CFrame.new(0, 0.56, -34),
			sz = Vector3.new(64, 0.08, 1.4),
			col = Color3.fromRGB(250, 172, 24),
		},
	}
	for _, g in guideLines do
		makeHubPart(g.name, g.sz, g.cf, g.col, Enum.Material.SmoothPlastic, propsFolder, false)
	end

	-- 1) Actual 3D Concrete Launch Pads (PAD 01–10) in semicircle facing Canyon Overlook (Rows 28, 29, 33, 46)
	local pads = hub:FindFirstChild("RocketPads")
	if pads ~= nil then
		for i = 1, 10 do
			local pad = pads:FindFirstChild("Pad_" .. tostring(i))
			if pad ~= nil and pad:IsA("BasePart") then
				-- Reposition into a clean semicircle facing the Canyon Overlook
				local angle = math.rad(-72 + (i - 1) * 16)
				local radius = 42
				local px = math.sin(angle) * radius
				local pz = -14 - math.cos(angle) * (radius * 0.68)
				pad.CFrame = CFrame.new(px, 0.65, pz) * CFrame.Angles(0, -angle, 0)
				pad.Size = Vector3.new(9.5, 0.8, 9.5)
				pad.Color = Color3.fromRGB(118, 124, 134)
				pad.Material = Enum.Material.Concrete

				-- Yellow hazard perimeter ring
				makeHubPart(
					"HazardTrim_" .. tostring(i),
					Vector3.new(10.3, 0.28, 10.3),
					pad.CFrame * CFrame.new(0, -0.22, 0),
					Color3.fromRGB(246, 196, 24),
					Enum.Material.SmoothPlastic,
					propsFolder,
					false
				)
				-- Steel gantry tower arm behind each pad
				makeHubPart(
					"GantryTower_" .. tostring(i),
					Vector3.new(1.1, 12.5, 1.1),
					pad.CFrame * CFrame.new(-3.8, 6.2, -3.2),
					Color3.fromRGB(196, 62, 42),
					Enum.Material.Metal,
					propsFolder,
					true
				)
				makeHubPart(
					"GantryArm_" .. tostring(i),
					Vector3.new(3.8, 0.7, 0.9),
					pad.CFrame * CFrame.new(-2.0, 9.8, -3.2),
					Color3.fromRGB(224, 182, 42),
					Enum.Material.Metal,
					propsFolder,
					false
				)

				-- Painted pad number flat on the tarmac (SurfaceGui on Top face — zero AlwaysOnTop!)
				local sg = Instance.new("SurfaceGui")
				sg.Name = "PadTarmacSign"
				sg.Face = Enum.NormalId.Top
				sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				sg.PixelsPerStud = 20
				sg.MaxDistance = 65
				sg.Parent = pad
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(1, 0.28)
				lbl.Position = UDim2.fromScale(0, 0.70)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.FredokaOne
				lbl.Text = string.format("PAD %02d", i)
				lbl.TextColor3 = Color3.fromRGB(252, 212, 44)
				lbl.TextScaled = true
				lbl.Parent = sg

				-- Interactive Launch ProximityPrompt on pad (Row 46)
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
			end
		end
	end

	-- Dramatic Canyon Overlook Glass Railing along the north overlook edge (Row 34)
	for seg = -4, 4 do
		local gx = seg * 12
		makeHubPart(
			"OverlookGlass_" .. tostring(seg),
			Vector3.new(11.4, 3.8, 0.35),
			CFrame.new(gx, 2.5, -52),
			Color3.fromRGB(168, 226, 255),
			Enum.Material.Glass,
			propsFolder,
			true,
			0.55
		)
		makeHubPart(
			"OverlookPost_" .. tostring(seg),
			Vector3.new(0.5, 4.2, 0.5),
			CFrame.new(gx + 5.9, 2.6, -52),
			Color3.fromRGB(72, 82, 98),
			Enum.Material.Metal,
			propsFolder,
			true
		)
	end
	makeHubPart(
		"OverlookTopRail",
		Vector3.new(108, 0.35, 0.6),
		CFrame.new(0, 4.55, -52),
		Color3.fromRGB(220, 228, 238),
		Enum.Material.Metal,
		propsFolder,
		true
	)

	-- 2) Tiered Stone-and-Gold Top-3 Leaderboard Plaza straight ahead of spawn (Rows 16, 31, 32, 33)
	local plaza = Instance.new("Folder")
	plaza.Name = "LeaderboardPlaza"
	plaza.Parent = hub

	-- Raised stone plaza dais
	makeHubPart(
		"PlazaBase",
		Vector3.new(30, 0.6, 14),
		CFrame.new(0, 0.5, -24),
		Color3.fromRGB(142, 146, 154),
		Enum.Material.Cobblestone,
		plaza,
		true
	)

	local podiumSpecs = {
		{
			rank = 1,
			x = 0,
			h = 4.2,
			color = Color3.fromRGB(238, 192, 48),
			trim = Color3.fromRGB(255, 228, 120),
			label = "#1 CHAMPION",
		},
		{
			rank = 2,
			x = -9.5,
			h = 3.0,
			color = Color3.fromRGB(196, 206, 218),
			trim = Color3.fromRGB(228, 236, 245),
			label = "#2 RUNNER-UP",
		},
		{
			rank = 3,
			x = 9.5,
			h = 2.2,
			color = Color3.fromRGB(205, 127, 50),
			trim = Color3.fromRGB(238, 168, 92),
			label = "#3 CONTENDER",
		},
	}
	for _, spec in podiumSpecs do
		local block = makeHubPart(
			"Podium_" .. tostring(spec.rank),
			Vector3.new(7.8, spec.h, 7.8),
			CFrame.new(spec.x, spec.h * 0.5 + 0.8, -23),
			Color3.fromRGB(108, 114, 126),
			Enum.Material.Concrete,
			plaza,
			true
		)
		-- Gold/silver/bronze cap trim
		makeHubPart(
			"PodiumCap_" .. tostring(spec.rank),
			Vector3.new(8.2, 0.45, 8.2),
			CFrame.new(spec.x, spec.h + 0.85, -23),
			spec.color,
			Enum.Material.Metal,
			plaza,
			true
		)
		makeSurfaceBoard(block, Enum.NormalId.Back, spec.label, "OPEN SLOT", spec.trim, 75)
	end

	local boardSpecs = {
		{
			name = "Board_BestDistance",
			x = -14,
			title = "BEST DISTANCE",
			color = Color3.fromRGB(56, 189, 248),
		},
		{
			name = "Board_BestScore",
			x = 0,
			title = "BEST SCORE",
			color = Color3.fromRGB(252, 212, 44),
		},
		{
			name = "Board_CotD",
			x = 14,
			title = "COURSE OF THE DAY",
			color = Color3.fromRGB(246, 118, 24),
		},
		{
			name = "Board_RaceWins",
			x = 28,
			title = "RACE WINS",
			color = Color3.fromRGB(232, 54, 68),
		},
	}
	for _, bSpec in boardSpecs do
		local board = makeHubPart(
			bSpec.name,
			Vector3.new(12, 8.0, 0.9),
			CFrame.new(bSpec.x, 9.6, -31),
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
	end

	-- Co-op Server Demolition Meter gantry cleanly mounted above Leaderboard Plaza
	local coopSign = makeHubPart(
		"CoopDemolitionMeter",
		Vector3.new(34, 4.6, 1.2),
		CFrame.new(0, 17.5, -31),
		Color3.fromRGB(22, 33, 52),
		Enum.Material.Metal,
		hub,
		false
	)
	makeSurfaceBoard(
		coopSign,
		Enum.NormalId.Back,
		"CO-OP SERVER DEMOLITION METER",
		"0 / 50,000 → FREE 5-MIN 2x RUBBLE FRENZY!",
		Color3.fromRGB(252, 212, 44),
		95
	)

	-- 3) EAST ZONE: Glowing COURSE OF THE DAY 3D Archway (Rows 33, 35)
	local cotdArch = Instance.new("Model")
	cotdArch.Name = "CotDArchway"
	cotdArch.Parent = hub
	for _, side in { -1, 1 } do
		makeHubPart(
			if side < 0 then "ArchPillarL" else "ArchPillarR",
			Vector3.new(2.2, 14, 2.2),
			CFrame.new(32, 7.5, -14 + side * 6.5),
			Color3.fromRGB(246, 128, 24),
			Enum.Material.Metal,
			cotdArch,
			true
		)
		makeHubPart(
			if side < 0 then "ArchStripL" else "ArchStripR",
			Vector3.new(0.4, 13, 0.4),
			CFrame.new(30.9, 7.5, -14 + side * 6.5),
			Color3.fromRGB(252, 212, 44),
			Enum.Material.Neon,
			cotdArch,
			false
		)
	end
	local archTop = makeHubPart(
		"ArchHeader",
		Vector3.new(2.6, 3.4, 16),
		CFrame.new(32, 15.2, -14),
		Color3.fromRGB(26, 36, 56),
		Enum.Material.Metal,
		cotdArch,
		false
	)
	makeSurfaceBoard(
		archTop,
		Enum.NormalId.Left,
		"COURSE OF THE DAY",
		"MAXED LOANER • DAILY BEST & COUNTDOWN",
		Color3.fromRGB(255, 224, 120),
		85
	)
	local cotdPromptHost = makeHubPart(
		"CotDPromptHost",
		Vector3.new(8, 0.6, 10),
		CFrame.new(32, 0.9, -14),
		Color3.fromRGB(246, 148, 24),
		Enum.Material.SmoothPlastic,
		cotdArch,
		false,
		0.45
	)
	local cotdPrompt = Instance.new("ProximityPrompt")
	cotdPrompt.ActionText = "Fly Daily Course"
	cotdPrompt.ObjectText = "Course of the Day Archway"
	cotdPrompt.HoldDuration = 0
	cotdPrompt.MaxActivationDistance = 14
	cotdPrompt.Parent = cotdPromptHost
	cotdPrompt.Triggered:Connect(onPromptCotD)

	-- 4) EAST ZONE: Physical 3D RACE PAD (FFA / 2v2) with glowing border & signboard (Rows 27, 33, 36)
	local racePad = makeHubPart(
		"HubRacePad",
		Vector3.new(12, 0.8, 12),
		CFrame.new(30, 0.9, 6),
		Color3.fromRGB(42, 52, 74),
		Enum.Material.Concrete,
		hub,
		true
	)
	local raceGlowBorder = makeHubPart(
		"RacePadBorder",
		Vector3.new(13.0, 0.35, 13.0),
		CFrame.new(30, 0.72, 6),
		Color3.fromRGB(232, 54, 68),
		Enum.Material.Neon,
		hub,
		false
	)
	local raceSignBoard = makeHubPart(
		"RacePadSignBoard",
		Vector3.new(1.0, 5.2, 11.0),
		CFrame.new(36.5, 4.6, 6),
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
	racePrompt.MaxActivationDistance = 14
	racePrompt.Parent = racePad
	racePrompt.Triggered:Connect(function(plr: Player)
		raceGlowBorder.Color = Color3.fromRGB(34, 214, 112)
		raceBodyLbl.Text = "1/4 READY\nLOBBY OPEN..."
		onPromptRacePad(plr)
	end)

	-- 5) Proper Steel-Truss Jumbotron Tower with framed LED bezel & support legs (Rows 30, 45)
	local jumboBaseCF = CFrame.new(26, 0, -28) * CFrame.Angles(0, math.rad(-28), 0)
	for _, legX in { -7.5, 7.5 } do
		makeHubPart(
			"JumboLeg",
			Vector3.new(1.4, 15, 1.4),
			jumboBaseCF * CFrame.new(legX, 7.5, 0),
			Color3.fromRGB(68, 76, 90),
			Enum.Material.Metal,
			propsFolder,
			true
		)
	end
	makeHubPart(
		"JumboBezel",
		Vector3.new(19.6, 11.4, 1.4),
		jumboBaseCF * CFrame.new(0, 12.2, 0),
		Color3.fromRGB(44, 52, 68),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	local jumbotron = makeHubPart(
		"HubJumbotron",
		Vector3.new(18.0, 9.8, 0.5),
		jumboBaseCF * CFrame.new(0, 12.2, 0.65),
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

	-- 6) WEST ZONE: Glass-Dome Cosmetic Pedestals #1–#4 with spinning 3D models & plaques (Rows 21, 33, 37)
	local pedFolder = hub:FindFirstChild("CosmeticPedestals")
	if pedFolder == nil then
		pedFolder = Instance.new("Folder")
		pedFolder.Name = "CosmeticPedestals"
		pedFolder.Parent = hub
	end
	local pedTimerPart = makeHubPart(
		"PedestalTimerSign",
		Vector3.new(1.0, 3.2, 16),
		CFrame.new(-35, 8.2, 4),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.Metal,
		pedFolder :: Instance,
		false
	)
	makeSurfaceBoard(
		pedTimerPart,
		Enum.NormalId.Right,
		"DAILY COSMETIC SHOP",
		"ROTATES IN 23:59:59",
		Color3.fromRGB(196, 132, 255),
		85
	)
	local pedLabels = {
		{ name = "HAZARD STRIPE", price = "◆ 49" },
		{ name = "SOLID GOLD SKIN", price = "◆ 249" },
		{ name = "FLAME TRAIL", price = "◆ 49" },
		{ name = "COMIC SHATTER FX", price = "◆ 99" },
	}
	for i = 1, 4 do
		local pedCF = CFrame.new(-30, 1.9, -7 + (i - 1) * 7.2)
		local ped = (pedFolder :: Instance):FindFirstChild("Pedestal_" .. tostring(i))
		if ped == nil or not ped:IsA("BasePart") then
			ped = makeHubPart(
				"Pedestal_" .. tostring(i),
				Vector3.new(4.2, 3.4, 4.2),
				pedCF,
				Color3.fromRGB(48, 58, 82),
				Enum.Material.Metal,
				pedFolder :: Instance,
				true
			)
		else
			ped.CFrame = pedCF
			ped.Size = Vector3.new(4.2, 3.4, 4.2)
			ped.Color = Color3.fromRGB(48, 58, 82)
			ped.Material = Enum.Material.Metal
		end
		local pedPart = ped :: BasePart
		-- Lit ring + translucent glass dome
		makeHubPart(
			"PedestalGlowRing_" .. tostring(i),
			Vector3.new(4.6, 0.3, 4.6),
			pedCF * CFrame.new(0, 1.75, 0),
			Color3.fromRGB(168, 92, 248),
			Enum.Material.Neon,
			pedFolder :: Instance,
			false
		)
		local dome = makeHubPart(
			"PedestalGlassDome_" .. tostring(i),
			Vector3.new(3.8, 5.2, 3.8),
			pedCF * CFrame.new(0, 4.4, 0),
			Color3.fromRGB(196, 232, 255),
			Enum.Material.Glass,
			pedFolder :: Instance,
			false,
			0.74
		)
		dome.CastShadow = false
		buildPedestalCosmeticModel(pedFolder :: Instance, pedCF * CFrame.new(0, 1.8, 0), i)
		local info = pedLabels[i]
		makeSurfaceBoard(
			pedPart,
			Enum.NormalId.Right,
			info.name,
			info.price,
			Color3.fromRGB(252, 212, 44),
			60
		)
		if pedPart:FindFirstChildOfClass("ProximityPrompt") == nil then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Inspect Cosmetic"
			prompt.ObjectText = info.name
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 12
			prompt.Parent = pedPart
			prompt.Triggered:Connect(function(plr: Player)
				onPromptPedestal(plr, i)
			end)
		end
	end

	-- 7) WEST/SOUTH: Environmental storytelling props & ROCKET GARAGE hangar archway (Row 38)
	local hangarX, hangarZ = -26, 22
	makeHubPart(
		"HangarPillarL",
		Vector3.new(3, 13, 3),
		CFrame.new(hangarX - 9, 7, hangarZ),
		Color3.fromRGB(78, 88, 106),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeHubPart(
		"HangarPillarR",
		Vector3.new(3, 13, 3),
		CFrame.new(hangarX + 9, 7, hangarZ),
		Color3.fromRGB(78, 88, 106),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	local hangarLint = makeHubPart(
		"HangarLintel",
		Vector3.new(22, 3.4, 3.2),
		CFrame.new(hangarX, 14.5, hangarZ),
		Color3.fromRGB(24, 36, 58),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	makeSurfaceBoard(
		hangarLint,
		Enum.NormalId.Front,
		"ROCKET GARAGE",
		"UPGRADE 4 TRACKS & LOADOUTS",
		Color3.fromRGB(56, 189, 248),
		85
	)

	-- Parked Fuel Truck prop
	makeHubPart(
		"FuelTruckCab",
		Vector3.new(5.5, 4.2, 4.2),
		CFrame.new(-14, 2.8, 22),
		Color3.fromRGB(232, 62, 52),
		Enum.Material.SmoothPlastic,
		propsFolder,
		true
	)
	local tankCyl = makeHubPart(
		"FuelTruckTank",
		Vector3.new(4.2, 9.5, 4.2),
		CFrame.new(-6.8, 3.2, 22) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(240, 242, 248),
		Enum.Material.Metal,
		propsFolder,
		true
	)
	tankCyl.Shape = Enum.PartType.Cylinder

	-- Caution cones, stacked tires, and floodlight towers
	for idx, conePos in
		{
			Vector3.new(-18, 1.3, 14),
			Vector3.new(-15, 1.3, 14),
			Vector3.new(18, 1.3, 14),
			Vector3.new(21, 1.3, 14),
		}
	do
		makeHubPart(
			"CautionCone_" .. tostring(idx),
			Vector3.new(1.2, 1.8, 1.2),
			CFrame.new(conePos),
			Color3.fromRGB(246, 118, 24),
			Enum.Material.SmoothPlastic,
			propsFolder,
			false
		)
	end
	for t = 0, 2 do
		local tire = makeHubPart(
			"StackedTire_" .. tostring(t),
			Vector3.new(1.0, 2.6, 2.6),
			CFrame.new(-20, 1.1 + t * 0.95, 17) * CFrame.Angles(0, 0, math.rad(90)),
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
	local byWins = table.clone(entries)
	table.sort(byWins, function(a, b)
		local aw = a.racesWon or 0
		local bw = b.racesWon or 0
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
			return tostring(math.floor(e.racesWon or 0)) .. " wins"
		end)
	)

	-- Place Top-3 player avatars (real DisplayName, never debug "PodiumAvatar") & evolved rockets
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
				if child:GetAttribute("IsPodiumRig") == true or child.Name == "PodiumAvatar" then
					child:Destroy()
				end
			end

			if entry ~= nil then
				local topCF = pod.CFrame * CFrame.new(0, pod.Size.Y * 0.5 + 0.45, 0)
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
							-- v2.3 Row 16/32: Set actual player DisplayName & disable raw instance nameplate
							rig.Name = entry.name
							rig:SetAttribute("IsPodiumRig", true)
							local hum = rig:FindFirstChildOfClass("Humanoid")
							if hum ~= nil then
								hum.DisplayName = entry.name
								hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
							end
							for _, d in rig:GetDescendants() do
								if d:IsA("BasePart") then
									d.Anchored = true
									d.CanCollide = false
								end
							end
							rig:PivotTo(topCF * CFrame.new(-1.5, 3.0, 0))
							rig.Parent = pod
						end
					end)
				end
			end
		end
	end
end

-- Modeled metallic gold Server King crown positioned cleanly above hair/hat (v2.3 Row 17)
function HubBuilder.updateServerKingCrown(kingUserId: number?)
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local head = if char ~= nil then char:FindFirstChild("Head") else nil
		if head ~= nil and head:IsA("BasePart") then
			local existingCrown = head:FindFirstChild("ServerKingCrown")
			local existingTag = head:FindFirstChild("ServerKingTag")
			if kingUserId ~= nil and plr.UserId == kingUserId then
				if existingCrown == nil then
					local crownModel = Instance.new("Model")
					crownModel.Name = "ServerKingCrown"
					crownModel.Parent = head

					local band = Instance.new("Part")
					band.Name = "CrownBand"
					band.Anchored = false
					band.CanCollide = false
					band.Massless = true
					band.Size = Vector3.new(1.25, 0.28, 1.25)
					band.Color = Color3.fromRGB(232, 184, 42)
					band.Material = Enum.Material.Metal
					band.CFrame = head.CFrame * CFrame.new(0, 1.48, 0)
					band.Parent = crownModel

					local w0 = Instance.new("WeldConstraint")
					w0.Part0 = head
					w0.Part1 = band
					w0.Parent = band

					-- 4 tapered crown spikes + subtle front jewel (zero blinding neon slab!)
					local offsets = {
						Vector3.new(0, 0.24, -0.52),
						Vector3.new(0, 0.24, 0.52),
						Vector3.new(-0.52, 0.24, 0),
						Vector3.new(0.52, 0.24, 0),
					}
					for idx, off in offsets do
						local spike = Instance.new("Part")
						spike.Name = "CrownPoint_" .. tostring(idx)
						spike.Anchored = false
						spike.CanCollide = false
						spike.Massless = true
						spike.Size = Vector3.new(0.24, 0.36, 0.24)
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
				if existingTag == nil then
					local bb = Instance.new("BillboardGui")
					bb.Name = "ServerKingTag"
					bb.Size = UDim2.fromOffset(144, 28)
					bb.StudsOffset = Vector3.new(0, 2.6, 0)
					bb.AlwaysOnTop = false
					bb.MaxDistance = 48
					bb.Parent = head
					local lbl = Instance.new("TextLabel")
					lbl.Size = UDim2.fromScale(1, 1)
					lbl.BackgroundColor3 = Color3.fromRGB(92, 58, 10)
					lbl.BackgroundTransparency = 0.18
					lbl.Font = Enum.Font.FredokaOne
					lbl.Text = "👑 SERVER KING"
					lbl.TextColor3 = Color3.fromRGB(252, 212, 44)
					lbl.TextScaled = true
					lbl.Parent = bb
					local c = Instance.new("UICorner")
					c.CornerRadius = UDim.new(0, 8)
					c.Parent = lbl
				end
			else
				if existingCrown ~= nil then
					existingCrown:Destroy()
				end
				if existingTag ~= nil then
					existingTag:Destroy()
				end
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
		Debris:AddItem(host, 2.5)
	end
end

function HubBuilder.updateCoopMeter(progress: number, goal: number, frenzyActive: boolean)
	local hub = Workspace:FindFirstChild("Hub")
	local sign = if hub ~= nil then hub:FindFirstChild("CoopDemolitionMeter") else nil
	local sg = if sign ~= nil then sign:FindFirstChild("BoardGui_Back") else nil
	local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
	local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
	if body ~= nil and body:IsA("TextLabel") then
		if frenzyActive then
			body.Text = "⚡ 2x SERVER RUBBLE FRENZY ACTIVE! FLY NOW!"
		else
			body.Text = string.format(
				"SERVER DESTRUCTION: %d / %d → FREE 5-MIN 2x FRENZY!",
				math.floor(progress),
				math.floor(goal)
			)
		end
	end
end

local JUMBO_TIPS = {
	"TIP: Smash lower load-bearing pillars to collapse entire towers!",
	"TIP: Hold AIR-BRAKE with Core Lock to line up high-value Cores!",
	"TIP: Ride glowing Thermal Updrafts to reach Sky Bonus Rings!",
}

function HubBuilder.updateJumbotron(
	flyers: { { name: string, distance: number, chainMultiplier: number } },
	serverKingName: string?,
	serverBestDist: number?
)
	local hub = Workspace:FindFirstChild("Hub")
	local jumbo = if hub ~= nil then hub:FindFirstChild("HubJumbotron") else nil
	local sg = if jumbo ~= nil then jumbo:FindFirstChild("BoardGui_Back") else nil
	local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
	local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
	if body ~= nil and body:IsA("TextLabel") then
		if #flyers == 0 then
			-- v2.3 Row 45: Cycle useful slides in 1-player servers instead of empty black screen
			local now = os.clock()
			if (now - lastJumbotronCycleAt) >= 6.0 then
				lastJumbotronCycleAt = now
				jumbotronCycleIdx = (jumbotronCycleIdx % 3) + 1
			end
			if jumbotronCycleIdx == 1 then
				local kingStr = if serverKingName ~= nil and serverKingName ~= ""
					then string.format(
						"%s — %dm",
						serverKingName,
						math.floor(serverBestDist or 0)
					)
					else "Unclaimed — Fly now!"
				body.Text = "SERVER RECORD\n" .. kingStr
			elseif jumbotronCycleIdx == 2 then
				body.Text =
					"TODAY'S COURSE OF THE DAY\nMaxed Loaner Rocket • Shared Seed\nWalk through the East Archway!"
			else
				local tip = JUMBO_TIPS[(math.floor(now / 6) % #JUMBO_TIPS) + 1]
				body.Text = "TIP OF THE DAY\n" .. tip
			end
		else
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
	local sign = if pedFolder ~= nil then pedFolder:FindFirstChild("PedestalTimerSign") else nil
	local sg = if sign ~= nil then sign:FindFirstChild("BoardGui_Right") else nil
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

return HubBuilder
