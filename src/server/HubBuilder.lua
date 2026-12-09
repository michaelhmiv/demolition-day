--!strict
--[[
	HubBuilder — constructs and updates the live 3D Social Hub Launch Bay (Rows 17-25, 26):
	- Numbered 3D Launch Pads (1-10) with player morphed rockets (Row 18)
	- Physical 3D Leaderboard Plaza & Top-3 Podium with 3D avatars & evolved rockets (Row 19)
	- Live "Server King" 3D gold crown & nameplate on the #1 player (Row 20)
	- Course of the Day 3D Archway with ProximityPrompt (Row 22)
	- Co-op Server Demolition Meter gantry above the launch bay (Row 23)
	- Live Hub Jumbotron displaying active flyers, distances & chains (Row 24)
	- Physical 3D Rotating Cosmetic Pedestals with ProximityPrompts & ROTATES IN HH:MM:SS timer (Row 25)
	- Physical Hub Race Pad with ProximityPrompt for FFA / 2v2 Races (Row 26)
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local FieldBuilder = require(script.Parent.FieldBuilder)

local HubBuilder = {}

local hubBuilt = false

export type PodiumEntry = {
	userId: number,
	name: string,
	bestDistance: number,
	bestScore: number,
	cotdDistance: number,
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
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = if canCollide ~= nil then canCollide else true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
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
	accentColor: Color3
): TextLabel
	local sg = Instance.new("SurfaceGui")
	sg.Name = "BoardGui_" .. face.Name
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.Parent = part

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(14, 22, 38)
	bg.BorderSizePixel = 0
	bg.Parent = sg

	local head = Instance.new("TextLabel")
	head.Name = "Header"
	head.Size = UDim2.new(1, -16, 0.24, 0)
	head.Position = UDim2.fromOffset(8, 6)
	head.BackgroundTransparency = 1
	head.Font = Enum.Font.FredokaOne
	head.Text = titleText
	head.TextColor3 = accentColor
	head.TextScaled = true
	head.Parent = bg

	local body = Instance.new("TextLabel")
	body.Name = "Body"
	body.Size = UDim2.new(1, -16, 0.70, 0)
	body.Position = UDim2.new(0, 8, 0.26, 0)
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.GothamBold
	body.Text = bodyText
	body.TextColor3 = Color3.fromRGB(242, 246, 255)
	body.TextScaled = true
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Parent = bg

	return body
end

function HubBuilder.ensureSocialHub(
	onPromptCotD: (Player) -> (),
	onPromptRacePad: (Player) -> (),
	onPromptPedestal: (Player, number) -> ()
)
	if hubBuilt then
		return
	end
	local hub = Workspace:FindFirstChild("Hub")
	if hub == nil then
		return
	end
	hubBuilt = true

	-- 1) Numbered 3D Launch Pads labels (1..10, Row 18)
	local pads = hub:FindFirstChild("RocketPads")
	if pads ~= nil then
		for i = 1, 10 do
			local pad = pads:FindFirstChild("Pad_" .. tostring(i))
			if
				pad ~= nil
				and pad:IsA("BasePart")
				and pad:FindFirstChild("PadNumberSign") == nil
			then
				local bb = Instance.new("BillboardGui")
				bb.Name = "PadNumberSign"
				bb.Size = UDim2.fromOffset(120, 34)
				bb.StudsOffset = Vector3.new(0, 1.5, 0)
				bb.MaxDistance = 120
				bb.Parent = pad

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(1, 1)
				lbl.BackgroundColor3 = Color3.fromRGB(14, 22, 38)
				lbl.BackgroundTransparency = 0.2
				lbl.Font = Enum.Font.FredokaOne
				lbl.Text = string.format("PAD %02d", i)
				lbl.TextColor3 = Color3.fromRGB(56, 189, 248)
				lbl.TextScaled = true
				lbl.Parent = bb
				local c = Instance.new("UICorner")
				c.CornerRadius = UDim.new(0, 6)
				c.Parent = lbl
			end
		end
	end

	-- 2) Physical 3D Leaderboard Plaza & Top-3 Podium right in front of hub spawn (Row 19)
	local plaza = Instance.new("Folder")
	plaza.Name = "LeaderboardPlaza"
	plaza.Parent = hub

	local podiumSpecs = {
		{ rank = 1, x = 0, h = 4.2, color = Color3.fromRGB(252, 212, 44), label = "#1" },
		{ rank = 2, x = -9, h = 3.0, color = Color3.fromRGB(203, 213, 225), label = "#2" },
		{ rank = 3, x = 9, h = 2.2, color = Color3.fromRGB(217, 119, 6), label = "#3" },
	}
	for _, spec in podiumSpecs do
		local block = makeHubPart(
			"Podium_" .. tostring(spec.rank),
			Vector3.new(7.5, spec.h, 7.5),
			CFrame.new(spec.x, spec.h * 0.5 + 0.5, -26),
			spec.color,
			Enum.Material.Metal,
			plaza,
			true
		)
		makeSurfaceBoard(
			block,
			Enum.NormalId.Back,
			spec.label,
			"OPEN SLOT",
			Color3.fromRGB(255, 255, 255)
		)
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
	}
	for _, bSpec in boardSpecs do
		local board = makeHubPart(
			bSpec.name,
			Vector3.new(12, 8.5, 0.8),
			CFrame.new(bSpec.x, 9.5, -34),
			Color3.fromRGB(24, 34, 52),
			Enum.Material.SmoothPlastic,
			plaza,
			true
		)
		makeSurfaceBoard(board, Enum.NormalId.Back, bSpec.title, "Fly to claim #1!", bSpec.color)
	end

	-- 3) Course of the Day 3D Archway (Row 22)
	local cotdArch = Instance.new("Model")
	cotdArch.Name = "CotDArchway"
	cotdArch.Parent = hub
	for _, side in { -1, 1 } do
		makeHubPart(
			if side < 0 then "ArchPillarL" else "ArchPillarR",
			Vector3.new(2.0, 14, 2.0),
			CFrame.new(-22 + side * 6.5, 7.5, -16),
			Color3.fromRGB(246, 118, 24),
			Enum.Material.Neon,
			cotdArch,
			true
		)
	end
	local archTop = makeHubPart(
		"ArchHeader",
		Vector3.new(16, 2.8, 2.4),
		CFrame.new(-22, 15.2, -16),
		Color3.fromRGB(252, 212, 44),
		Enum.Material.Neon,
		cotdArch,
		false
	)
	makeSurfaceBoard(
		archTop,
		Enum.NormalId.Back,
		"COURSE OF THE DAY",
		"RACE THE GOLDEN GHOST!",
		Color3.fromRGB(255, 240, 172)
	)
	local cotdPromptHost = makeHubPart(
		"CotDPromptHost",
		Vector3.new(8, 1.2, 8),
		CFrame.new(-22, 1.2, -16),
		Color3.fromRGB(246, 118, 24),
		Enum.Material.SmoothPlastic,
		cotdArch,
		false
	)
	cotdPromptHost.Transparency = 0.6
	local cotdPrompt = Instance.new("ProximityPrompt")
	cotdPrompt.ActionText = "Fly Daily Course"
	cotdPrompt.ObjectText = "Course of the Day Archway"
	cotdPrompt.HoldDuration = 0
	cotdPrompt.MaxActivationDistance = 14
	cotdPrompt.Parent = cotdPromptHost
	cotdPrompt.Triggered:Connect(onPromptCotD)

	-- 4) Co-op Server Demolition Meter gantry above the launch bay (Row 23)
	local coopSign = makeHubPart(
		"CoopDemolitionMeter",
		Vector3.new(30, 5.2, 1.2),
		CFrame.new(0, 19.5, -34),
		Color3.fromRGB(22, 33, 52),
		Enum.Material.SmoothPlastic,
		hub,
		false
	)
	makeSurfaceBoard(
		coopSign,
		Enum.NormalId.Back,
		"CO-OP SERVER DEMOLITION METER",
		"0 / 50,000 → FREE 5-MIN 2x RUBBLE FRENZY!",
		Color3.fromRGB(252, 212, 44)
	)

	-- 5) Live Hub Jumbotron displaying active flyers (Row 24)
	local jumbotron = makeHubPart(
		"HubJumbotron",
		Vector3.new(18, 10, 1.0),
		CFrame.new(26, 10.5, -18) * CFrame.Angles(0, math.rad(-25), 0),
		Color3.fromRGB(16, 26, 44),
		Enum.Material.SmoothPlastic,
		hub,
		true
	)
	makeSurfaceBoard(
		jumbotron,
		Enum.NormalId.Back,
		"LIVE FLYERS — JUMBOTRON",
		"No flyers airborne yet.\nTap SPECTATE to ride along!",
		Color3.fromRGB(36, 198, 255)
	)

	-- 6) Physical 3D Rotating Cosmetic Pedestals with ProximityPrompts & Countdown (Row 25)
	local pedFolder = hub:FindFirstChild("CosmeticPedestals")
	if pedFolder == nil then
		pedFolder = Instance.new("Folder")
		pedFolder.Name = "CosmeticPedestals"
		pedFolder.Parent = hub
	end
	local pedTimerPart = makeHubPart(
		"PedestalTimerSign",
		Vector3.new(16, 2.8, 0.8),
		CFrame.new(22, 8.5, 14),
		Color3.fromRGB(24, 34, 52),
		Enum.Material.SmoothPlastic,
		pedFolder :: Instance,
		false
	)
	makeSurfaceBoard(
		pedTimerPart,
		Enum.NormalId.Front,
		"DAILY COSMETIC SHOP",
		"ROTATES IN 23:59:59",
		Color3.fromRGB(180, 110, 255)
	)
	for i = 1, 4 do
		local ped = (pedFolder :: Instance):FindFirstChild("Pedestal_" .. tostring(i))
		if ped == nil then
			ped = makeHubPart(
				"Pedestal_" .. tostring(i),
				Vector3.new(4.2, 2.4, 4.2),
				CFrame.new(13 + i * 5.2, 1.7, 14),
				Color3.fromRGB(36, 48, 72),
				Enum.Material.Metal,
				pedFolder :: Instance,
				true
			)
		end
		if
			ped ~= nil
			and ped:IsA("BasePart")
			and ped:FindFirstChildOfClass("ProximityPrompt") == nil
		then
			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Inspect Cosmetic"
			prompt.ObjectText = "Daily Pedestal #" .. tostring(i)
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = 12
			prompt.Parent = ped
			prompt.Triggered:Connect(function(plr: Player)
				onPromptPedestal(plr, i)
			end)
		end
	end

	-- 7) Physical Hub Race Pad (FFA / 2v2 Queue — Row 26)
	local racePad = makeHubPart(
		"HubRacePad",
		Vector3.new(12, 1.0, 12),
		CFrame.new(22, 1.0, -4),
		Color3.fromRGB(232, 46, 62),
		Enum.Material.Neon,
		hub,
		true
	)
	local racePrompt = Instance.new("ProximityPrompt")
	racePrompt.ActionText = "Queue Race (FFA / 2v2)"
	racePrompt.ObjectText = "Multiplayer Race Pad"
	racePrompt.HoldDuration = 0
	racePrompt.MaxActivationDistance = 14
	racePrompt.Parent = racePad
	racePrompt.Triggered:Connect(onPromptRacePad)

	local raceBB = Instance.new("BillboardGui")
	raceBB.Name = "RacePadSign"
	raceBB.Size = UDim2.fromOffset(220, 54)
	raceBB.StudsOffset = Vector3.new(0, 5.5, 0)
	raceBB.AlwaysOnTop = true
	raceBB.Parent = racePad
	local raceLbl = Instance.new("TextLabel")
	raceLbl.Size = UDim2.fromScale(1, 1)
	raceLbl.BackgroundColor3 = Color3.fromRGB(16, 22, 38)
	raceLbl.BackgroundTransparency = 0.15
	raceLbl.Font = Enum.Font.FredokaOne
	raceLbl.Text = "RACE PAD • FFA & 2v2"
	raceLbl.TextColor3 = Color3.fromRGB(255, 220, 120)
	raceLbl.TextScaled = true
	raceLbl.Parent = raceBB
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0, 8)
	rc.Parent = raceLbl
end

-- Updates Top-3 Podium with actual 3D Roblox avatars & evolved rockets + Leaderboard Boards (Row 19)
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

	-- Place Top-3 player avatars & evolved rockets on Podium_1..3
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
			local oldAvatar = pod:FindFirstChild("PodiumAvatar")
			if oldAvatar ~= nil then
				oldAvatar:Destroy()
			end

			if entry ~= nil then
				local topCF = pod.CFrame * CFrame.new(0, pod.Size.Y * 0.5, 0)
				if entry.trackLevels ~= nil then
					FieldBuilder.buildRocketMorphModel(
						pod,
						topCF * CFrame.new(1.8, 0.2, 0),
						entry.trackLevels,
						entry.equippedSkin or "",
						entry.condemnLevel or 0
					)
				end
				-- Spawn actual 3D Roblox avatar on podium (async-safe)
				if entry.userId > 0 then
					task.spawn(function()
						local ok, rig = pcall(function()
							return Players:CreateHumanoidModelFromUserId(entry.userId)
						end)
						if ok and rig ~= nil and pod.Parent ~= nil then
							rig.Name = "PodiumAvatar"
							for _, d in rig:GetDescendants() do
								if d:IsA("BasePart") then
									d.Anchored = true
									d.CanCollide = false
								end
							end
							rig:PivotTo(topCF * CFrame.new(-1.6, 3.0, 0))
							rig.Parent = pod
						end
					end)
				end
			end
		end
	end
end

-- Live "Server King" 3D crown & gold nameplate on the #1 player (Row 20)
function HubBuilder.updateServerKingCrown(kingUserId: number?)
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local head = if char ~= nil then char:FindFirstChild("Head") else nil
		if head ~= nil and head:IsA("BasePart") then
			local existingCrown = head:FindFirstChild("ServerKingCrown")
			local existingTag = head:FindFirstChild("ServerKingTag")
			if kingUserId ~= nil and plr.UserId == kingUserId then
				if existingCrown == nil then
					local crown = Instance.new("Part")
					crown.Name = "ServerKingCrown"
					crown.Anchored = false
					crown.CanCollide = false
					crown.Size = Vector3.new(1.8, 0.7, 1.8)
					crown.Color = Color3.fromRGB(252, 212, 44)
					crown.Material = Enum.Material.Neon
					crown.CFrame = head.CFrame * CFrame.new(0, 1.15, 0)
					crown.Parent = head
					local weld = Instance.new("WeldConstraint")
					weld.Part0 = head
					weld.Part1 = crown
					weld.Parent = crown
				end
				if existingTag == nil then
					local bb = Instance.new("BillboardGui")
					bb.Name = "ServerKingTag"
					bb.Size = UDim2.fromOffset(170, 34)
					bb.StudsOffset = Vector3.new(0, 2.5, 0)
					bb.AlwaysOnTop = true
					bb.Parent = head
					local lbl = Instance.new("TextLabel")
					lbl.Size = UDim2.fromScale(1, 1)
					lbl.BackgroundColor3 = Color3.fromRGB(120, 74, 8)
					lbl.BackgroundTransparency = 0.15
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

function HubBuilder.updateCoopMeter(progress: number, goal: number, frenzyActive: boolean)
	local hub = Workspace:FindFirstChild("Hub")
	local sign = if hub ~= nil then hub:FindFirstChild("CoopDemolitionMeter") else nil
	local sg = if sign ~= nil then sign:FindFirstChild("BoardGui_Back") else nil
	local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
	local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
	if body ~= nil and body:IsA("TextLabel") then
		if frenzyActive then
			body.Text = "2x SERVER RUBBLE FRENZY ACTIVE! FLY NOW!"
		else
			body.Text = string.format(
				"SERVER DESTRUCTION: %d / %d → FREE 5-MIN 2x FRENZY!",
				math.floor(progress),
				math.floor(goal)
			)
		end
	end
end

function HubBuilder.updateJumbotron(
	flyers: { { name: string, distance: number, chainMultiplier: number } }
)
	local hub = Workspace:FindFirstChild("Hub")
	local jumbo = if hub ~= nil then hub:FindFirstChild("HubJumbotron") else nil
	local sg = if jumbo ~= nil then jumbo:FindFirstChild("BoardGui_Back") else nil
	local frame = if sg ~= nil then sg:FindFirstChildOfClass("Frame") else nil
	local body = if frame ~= nil then frame:FindFirstChild("Body") else nil
	if body ~= nil and body:IsA("TextLabel") then
		if #flyers == 0 then
			body.Text = "No flyers airborne yet.\nTap LAUNCH! or SPECTATE!"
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
	local sg = if sign ~= nil then sign:FindFirstChild("BoardGui_Front") else nil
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

return HubBuilder
