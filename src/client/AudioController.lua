--!strict
--[[
	AudioController — dynamic flight & demolition audio engine (#36, #66, #85-#90).

	Uses Roblox built-in client sounds (`rbxasset://sounds/...`) so zero
	third-party asset permission errors occur in-engine, with dynamic pitch,
	volume, pentatonic chain escalation (#88), explosion ducking (#90), and
	single-table swap-in for custom Creator Hub audio IDs.
]]

local SoundService = game:GetService("SoundService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CosmeticShop = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CosmeticShop"))
local PickupJuice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickupJuice"))
local HubLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HubLayout"))
local AudioDesign = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AudioDesign"))

local AudioController = {}

-- Swap in custom Creator Hub rbxassetid:// assets here at Stage 5 if desired
AudioController.SOUND_IDS = {
	thrusterLoop = "rbxasset://sounds/Rocket whoosh 01.wav",
	windLoop = "rbxasset://sounds/action_falling.mp3",
	glassImpact = "rbxasset://sounds/electronicpingshort.wav",
	woodImpact = "rbxasset://sounds/impact_generic.mp3",
	stoneImpact = "rbxasset://sounds/impact_explosion_03.mp3",
	steelImpact = "rbxasset://sounds/metal_clang.mp3",
	explosion = "rbxasset://sounds/impact_explosion_03.mp3",
	sputter = "rbxasset://sounds/action_footsteps_plastic.mp3",
	pickup = "rbxasset://sounds/electronicpingshort.wav",
	-- FP4 rows 295/283: distinct pickup-chime rows + updraft whoosh.
	pickupLow = "rbxasset://sounds/impact_generic.mp3",
	pickupHigh = "rbxasset://sounds/electronicpingshort.wav",
	updraftWhoosh = "rbxasset://sounds/Rocket whoosh 01.wav",
	gateChime = "rbxasset://sounds/victory.wav",
	odometerTick = "rbxasset://sounds/button.wav",
	bgmLoop = "rbxasset://sounds/music_loop.mp3",
	-- FP4 row 198: horn/thruster packs reuse built-in rows with distinct
	-- pitch/volume shaping until Creator Hub audio IDs land (row 13b).
	hornJet = "rbxasset://sounds/Rocket whoosh 01.wav",
	hornPlasma = "rbxasset://sounds/electronicpingshort.wav",
	hornAirhorn = "rbxasset://sounds/victory.wav",
	hornTrain = "rbxasset://sounds/electronicpingshort.wav",
}

-- Row 296: pentatonic chain pitch lives in PickupJuice.chainPitch.

local audioFolder: Folder? = nil
local thrusterSound: Sound? = nil
local windSound: Sound? = nil
local sputterSound: Sound? = nil
local bgmSound: Sound? = nil
local hubHumSound: Sound? = nil
local musicMuted = false
-- Fix Pass 4 row 116: SFX mute is independent of the music mute. One-shots
-- and the thruster/wind/sputter loops all honour it; BGM does not.
local sfxMuted = false
local duckUntil = 0
local inFlight = false
-- FP5 item 193: equipped Audio Pack drives Chain Level-Up stingers.
local equippedAudioFxId = ""
-- FP5 Section 12: adaptive stem sounds, updraft loop, menu duck, groups.
local bgmLayer2: Sound? = nil
local bgmLayer3: Sound? = nil
local updraftLoopSound: Sound? = nil
local menuOpen = false
local soundGroups: { [string]: SoundGroup? } = {}
local stemTargets: AudioDesign.StemVolumes = { layer1 = 0, layer2 = 0, layer3 = 0 }
local cascadeTick = 0

local function makeSound(
	name: string,
	id: string,
	looped: boolean,
	volume: number,
	groupName: string?
): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Looped = looped
	s.Volume = volume
	if groupName ~= nil and soundGroups[groupName] ~= nil then
		s.SoundGroup = soundGroups[groupName]
	end
	if audioFolder ~= nil then
		s.Parent = audioFolder
	else
		s.Parent = SoundService
	end
	return s
end

-- FP5 item 175: hub music mix is calmer/groovier than the flight mix;
-- setInFlight crossfades the shared BGM loop between the two mixes.
-- Item 290: Music / SFX / UI / Ambience groups + master SFX compressor.
local function createSoundGroups()
	if next(soundGroups) ~= nil then
		return
	end
	for _, groupName in AudioDesign.SOUND_GROUPS do
		local group = Instance.new("SoundGroup")
		group.Name = groupName
		group.Parent = SoundService
		soundGroups[groupName] = group
	end
	local compSettings = AudioDesign.compressorSettings()
	local compressor = Instance.new("CompressorSoundEffect")
	compressor.Name = "MasterSfxCompressor"
	compressor.Threshold = compSettings.thresholdDb
	compressor.Ratio = compSettings.ratio
	compressor.Attack = compSettings.attackSeconds
	compressor.Release = compSettings.releaseSeconds
	compressor.Parent = soundGroups.SFX
end

local function stemSound(layer: number): Sound?
	if layer == 1 then
		return bgmSound
	elseif layer == 2 then
		return bgmLayer2
	end
	return bgmLayer3
end

local function applyStemVolumes(targets: AudioDesign.StemVolumes, duck: number)
	stemTargets = targets
	local vols = { targets.layer1, targets.layer2, targets.layer3 }
	for layer = 1, 3 do
		local snd = stemSound(layer)
		if snd ~= nil then
			snd.Volume = if musicMuted then 0 else vols[layer] * duck
		end
	end
end

-- Item 276: crossfade all three stems between hub and flight mixes.
local function crossfadeBgm(targets: AudioDesign.StemVolumes, targetSpeed: number)
	local mix = HubLayout.HUB_MUSIC_MIX
	local fromVols = { stemTargets.layer1, stemTargets.layer2, stemTargets.layer3 }
	local toVols = { targets.layer1, targets.layer2, targets.layer3 }
	local fromSpeed = if bgmSound ~= nil then bgmSound.PlaybackSpeed else targetSpeed
	local steps = math.max(1, math.floor(mix.crossfadeSeconds / 0.1))
	stemTargets = targets
	task.spawn(function()
		for stepIdx = 1, steps do
			task.wait(0.1)
			local frac = stepIdx / steps
			local blended: AudioDesign.StemVolumes = {
				layer1 = fromVols[1] + (toVols[1] - fromVols[1]) * frac,
				layer2 = fromVols[2] + (toVols[2] - fromVols[2]) * frac,
				layer3 = fromVols[3] + (toVols[3] - fromVols[3]) * frac,
			}
			applyStemVolumes(blended, 1)
			local speedNow = fromSpeed + (targetSpeed - fromSpeed) * frac
			for layer = 1, 3 do
				local snd = stemSound(layer)
				if snd ~= nil then
					snd.PlaybackSpeed = speedNow
				end
			end
			if musicMuted then
				return
			end
		end
	end)
end

function AudioController.init()
	if audioFolder ~= nil then
		return
	end
	createSoundGroups()
	local folder = Instance.new("Folder")
	folder.Name = "DemolitionAudio"
	folder.Parent = SoundService
	audioFolder = folder

	thrusterSound =
		makeSound("ThrusterLoop", AudioController.SOUND_IDS.thrusterLoop, true, 0, "SFX")
	windSound = makeSound("WindLoop", AudioController.SOUND_IDS.windLoop, true, 0, "SFX")
	sputterSound = makeSound("SputterLoop", AudioController.SOUND_IDS.sputter, true, 0, "SFX")
	bgmSound = makeSound(
		"ArcadeBGM_Layer1Groove",
		AudioController.SOUND_IDS.bgmLoop,
		true,
		HubLayout.HUB_MUSIC_MIX.hubVolume,
		"Music"
	)
	bgmLayer2 =
		makeSound("ArcadeBGM_Layer2Drums", AudioController.SOUND_IDS.bgmLoop, true, 0, "Music")
	bgmLayer3 =
		makeSound("ArcadeBGM_Layer3Synth", AudioController.SOUND_IDS.bgmLoop, true, 0, "Music")
	stemTargets = { layer1 = HubLayout.HUB_MUSIC_MIX.hubVolume, layer2 = 0, layer3 = 0 }
	-- Row 153: low hydraulic hum under the hub ambience.
	hubHumSound =
		makeSound("HubHumLoop", AudioController.SOUND_IDS.thrusterLoop, true, 0, "Ambience")
	if hubHumSound ~= nil then
		hubHumSound.PlaybackSpeed = 0.42
	end

	if bgmSound ~= nil and not musicMuted then
		bgmSound.PlaybackSpeed = HubLayout.HUB_MUSIC_MIX.hubPlaybackSpeed
		pcall(function()
			bgmSound:Play()
		end)
	end
	for layer = 2, 3 do
		local stem = stemSound(layer)
		if stem ~= nil then
			stem.PlaybackSpeed = HubLayout.HUB_MUSIC_MIX.hubPlaybackSpeed
			if not musicMuted then
				pcall(function()
					stem:Play()
				end)
			end
		end
	end
	GuiService.MenuOpened:Connect(function()
		AudioController.setMenuOpen(true)
	end)
	GuiService.MenuClosed:Connect(function()
		AudioController.setMenuOpen(false)
	end)

	-- v2.3 Row 50: Subtle ambient hub audio (light wind + occasional distant rocket launch)
	task.spawn(function()
		while true do
			task.wait(11)
			if not inFlight and not musicMuted and not sfxMuted then
				if hubHumSound ~= nil then
					hubHumSound.Volume = 0.035
					if not hubHumSound.IsPlaying then
						pcall(function()
							hubHumSound:Play()
						end)
					end
				end
				if windSound ~= nil then
					windSound.Volume = 0.04
					windSound.PlaybackSpeed = 0.65
					if not windSound.IsPlaying then
						pcall(function()
							windSound:Play()
						end)
					end
				end
				local distant = makeSound(
					"HubDistantLaunch",
					AudioController.SOUND_IDS.thrusterLoop,
					false,
					0.08,
					"Ambience"
				)
				distant.PlaybackSpeed = 0.55
				pcall(function()
					distant:Play()
				end)
				task.delay(2.5, function()
					if distant.Parent ~= nil then
						distant:Destroy()
					end
				end)
			end
		end
	end)
end

function AudioController.toggleMusicMute(): boolean
	musicMuted = not musicMuted
	local mix = HubLayout.HUB_MUSIC_MIX
	local targets: AudioDesign.StemVolumes = if musicMuted
		then { layer1 = 0, layer2 = 0, layer3 = 0 }
		elseif inFlight then AudioDesign.musicStemVolumes({
			inFlight = true,
			chainMult = 1,
			distance = 0,
		})
		else { layer1 = mix.hubVolume, layer2 = 0, layer3 = 0 }
	applyStemVolumes(targets, 1)
	local speed = if inFlight then mix.flightPlaybackSpeed else mix.hubPlaybackSpeed
	for layer = 1, 3 do
		local snd = stemSound(layer)
		if snd ~= nil then
			snd.PlaybackSpeed = speed
		end
	end
	return musicMuted
end

-- Fix Pass 4 row 116: SEPARATE SFX toggle (settings menu).
function AudioController.toggleSfxMute(): boolean
	sfxMuted = not sfxMuted
	if sfxMuted then
		if hubHumSound ~= nil then
			hubHumSound.Volume = 0
		end
		if thrusterSound ~= nil then
			thrusterSound.Volume = 0
		end
		if windSound ~= nil then
			windSound.Volume = 0
		end
		if sputterSound ~= nil then
			sputterSound.Volume = 0
		end
	else
		if not inFlight and hubHumSound ~= nil and not hubHumSound.IsPlaying then
			hubHumSound.Volume = 0.035
			pcall(function()
				hubHumSound:Play()
			end)
		end
		-- Unmuting restores the flight loops when a run is live.
		if inFlight and thrusterSound ~= nil and not thrusterSound.IsPlaying then
			thrusterSound.Volume = 0.28
			pcall(function()
				thrusterSound:Play()
			end)
		end
		if inFlight and windSound ~= nil and not windSound.IsPlaying then
			windSound.Volume = 0.14
			pcall(function()
				windSound:Play()
			end)
		end
	end
	return sfxMuted
end

function AudioController.setSfxMuted(muted: boolean)
	if muted ~= sfxMuted then
		AudioController.toggleSfxMute()
	end
end

function AudioController.isMusicMuted(): boolean
	return musicMuted
end

function AudioController.isSfxMuted(): boolean
	return sfxMuted
end

function AudioController.setInFlight(flying: boolean)
	inFlight = flying
	if flying then
		crossfadeBgm(
			AudioDesign.musicStemVolumes({ inFlight = true, chainMult = 1, distance = 0 }),
			HubLayout.HUB_MUSIC_MIX.flightPlaybackSpeed
		)
		if hubHumSound ~= nil then
			hubHumSound.Volume = 0
		end
		if thrusterSound ~= nil and not sfxMuted and not menuOpen then
			thrusterSound.Volume = 0.28
			thrusterSound.PlaybackSpeed = 1.0
			if not thrusterSound.IsPlaying then
				pcall(function()
					thrusterSound:Play()
				end)
			end
		end
		if windSound ~= nil and not sfxMuted and not menuOpen then
			windSound.Volume = 0.14
			windSound.PlaybackSpeed = 0.9
			if not windSound.IsPlaying then
				pcall(function()
					windSound:Play()
				end)
			end
		end
	else
		crossfadeBgm(
			AudioDesign.musicStemVolumes({ inFlight = false }),
			HubLayout.HUB_MUSIC_MIX.hubPlaybackSpeed
		)
		if not sfxMuted and hubHumSound ~= nil and not hubHumSound.IsPlaying then
			hubHumSound.Volume = 0.035
			pcall(function()
				hubHumSound:Play()
			end)
		end
		if thrusterSound ~= nil then
			thrusterSound.Volume = 0
		end
		if windSound ~= nil then
			windSound.Volume = 0
		end
		if sputterSound ~= nil then
			sputterSound.Volume = 0
		end
		AudioController.setUpdraftLoop(false)
	end
end

-- Continuously scales thruster (#85), wind (#86), sputter (#89), and BGM ducking/intensity (#90)
-- FP5 items 276/277/289/299: stem volumes follow AudioDesign rules, massive
-- blasts duck the stems -4 dB for 0.3s, the sputter follows the cough-cough-
-- sputter rhythm, and an open Roblox menu silences the flight loops.
function AudioController.updateFlight(
	speed: number,
	airBrake: boolean,
	sputterActive: boolean,
	chainMult: number,
	throttleNorm: number?,
	distance: number?,
	raceSecondsLeft: number?
)
	if not inFlight or sfxMuted then
		return
	end
	local speedNorm = math.clamp((speed - 25) / 85, 0, 1.3)
	local afterburnerBoost = 0
	if throttleNorm ~= nil and throttleNorm > 1.15 and not airBrake then
		afterburnerBoost = 0.28
	end
	if thrusterSound ~= nil then
		if menuOpen then
			thrusterSound.Volume = 0
		elseif airBrake then
			thrusterSound.Volume = 0.10
		else
			thrusterSound.Volume = 0.22 + speedNorm * 0.28 + afterburnerBoost * 0.3
		end
		thrusterSound.PlaybackSpeed = PickupJuice.thrusterPitch(speedNorm, airBrake)
			+ if airBrake then 0 else afterburnerBoost
	end
	if windSound ~= nil then
		if menuOpen then
			windSound.Volume = 0
		else
			windSound.Volume = math.clamp(speedNorm * 0.28, 0.04, 0.36)
			windSound.PlaybackSpeed = PickupJuice.windPitch(speedNorm, airBrake)
		end
	end
	if sputterSound ~= nil then
		if sputterActive and not menuOpen then
			local phase = AudioDesign.sputterPatternAt(os.clock())
			sputterSound.Volume = phase.volume
			sputterSound.PlaybackSpeed = phase.pitch
			if not sputterSound.IsPlaying then
				pcall(function()
					sputterSound:Play()
				end)
			end
		else
			sputterSound.Volume = 0
		end
	end
	if not musicMuted then
		local now = os.clock()
		local targets = AudioDesign.musicStemVolumes({
			inFlight = true,
			chainMult = chainMult,
			distance = distance or 0,
			raceSecondsLeft = raceSecondsLeft,
		})
		local duck = AudioDesign.duckFactor(duckUntil, now)
		local vols = { targets.layer1, targets.layer2, targets.layer3 }
		for layer = 1, 3 do
			local snd = stemSound(layer)
			if snd ~= nil then
				local goal = vols[layer] * duck
				snd.Volume = snd.Volume + (goal - snd.Volume) * 0.3
			end
		end
		stemTargets = targets
		local stemSpeed = 1.0 + math.clamp((chainMult - 1) * 0.035, 0, 0.14)
		for layer = 1, 3 do
			local snd = stemSound(layer)
			if snd ~= nil then
				snd.PlaybackSpeed = stemSpeed
			end
		end
	end
end

local function playOneShot(id: string, volume: number, pitch: number, groupName: string?)
	if sfxMuted then
		return
	end
	local s = makeSound("OneShot", id, false, volume, groupName or "SFX")
	s.PlaybackSpeed = pitch
	pcall(function()
		s:Play()
	end)
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(3.0, function()
		if s.Parent ~= nil then
			s:Destroy()
		end
	end)
end

local function playPattern(notes: { AudioDesign.AudioNote }, groupName: string?)
	if sfxMuted then
		return
	end
	for _, note in notes do
		local soundId = AudioController.SOUND_IDS[note.soundKey]
		if type(soundId) ~= "string" then
			soundId = AudioController.SOUND_IDS.woodImpact
		end
		if note.delaySeconds > 0.01 then
			local delaySec = note.delaySeconds
			task.delay(delaySec, function()
				playOneShot(soundId, note.volume, note.pitch, groupName)
			end)
		else
			playOneShot(soundId, note.volume, note.pitch, groupName)
		end
	end
end

-- Fix Pass 4 row 112: crisp UI click fired by UiTheme's press-bounce hook.
function AudioController.playUiClick()
	if sfxMuted then
		return
	end
	playOneShot(AudioController.SOUND_IDS.odometerTick, 0.3, 1.25, "UI")
end

-- Material-specific impact SFX (#87) + pentatonic chain pitch escalation (#88)
-- FP5 items 277/279/280: two layers (crisp transient + impulse-scaled sub
-- thump), per-hit pitch jitter 0.92-1.08, and the -4 dB / 0.3s duck under
-- massive Core/Propane blasts.
function AudioController.playImpact(
	materialId: string,
	chainMult: number,
	isExplosive: boolean,
	isCore: boolean,
	impulse: number?
)
	local pitchMult = PickupJuice.chainPitch(chainMult)
	local jitter = AudioDesign.pitchJitter(math.random())
	local imp = impulse or 120
	if isExplosive then
		duckUntil = AudioDesign.duckUntilFor(os.clock(), true)
		playOneShot(AudioController.SOUND_IDS.explosion, 0.72, 0.85 * jitter)
		playOneShot(
			AudioController.SOUND_IDS.explosion,
			AudioDesign.subThumpVolume("stone", math.max(imp, 240)),
			0.42
		)
		return
	end
	local matAudio = PickupJuice.materialAudio(materialId)
	local soundId = AudioController.SOUND_IDS[matAudio.soundKey]
	if type(soundId) ~= "string" then
		soundId = AudioController.SOUND_IDS.woodImpact
	end
	playOneShot(soundId, matAudio.volume, matAudio.basePitch * pitchMult * jitter)
	playOneShot(
		AudioController.SOUND_IDS.explosion,
		AudioDesign.subThumpVolume(materialId, imp),
		0.42
	)
	if isCore then
		duckUntil = AudioDesign.duckUntilFor(os.clock(), true)
		playOneShot(AudioController.SOUND_IDS.gateChime, 0.55, 1.1)
	end
end

-- Row 295: distinct musical chimes — fuel glugs, shield hums crystalline,
-- score rings bright (two-note Juice patterns).
function AudioController.playPickup(kind: string)
	for _, note in PickupJuice.pickupChimePattern(kind) do
		local soundId = AudioController.SOUND_IDS[note.soundKey]
		if type(soundId) ~= "string" then
			soundId = AudioController.SOUND_IDS.pickup
		end
		if note.delaySeconds <= 0.01 then
			playOneShot(soundId, note.volume, note.pitch)
		else
			task.delay(note.delaySeconds, function()
				playOneShot(soundId, note.volume, note.pitch)
			end)
		end
	end
end

-- Row 283 + FP5 item 296: rising whoosh + wind-chime sparkle on entry.
function AudioController.playUpdraftWhoosh()
	playPattern(AudioDesign.updraftChimePattern(), "SFX")
end

-- FP5 item 285: brass/synth stinger through a record (PB/friend) gate.
function AudioController.playGateStinger(gateLabel: string?)
	local isRecord = type(gateLabel) == "string"
		and string.find(gateLabel :: string, "BEST", 1, true) ~= nil
	playPattern(AudioDesign.gateStingerPattern(isRecord), "SFX")
end

function AudioController.playGateShatter()
	AudioController.playGateStinger(nil)
end

-- FP5 item 48: dramatic reignition roar when a fuel cell cancels the
-- 0% engine-out glide.
function AudioController.playReignitionRoar()
	playOneShot(AudioController.SOUND_IDS.thrusterLoop, 0.7, 0.55)
	playOneShot(AudioController.SOUND_IDS.explosion, 0.4, 0.8)
end

-- FP5 item 49: celebratory chime for a CLUTCH SAVE! sub-5% fuel grab.
function AudioController.playClutchSave()
	playOneShot(AudioController.SOUND_IDS.gateChime, 0.6, 1.5)
	task.delay(0.09, function()
		playOneShot(AudioController.SOUND_IDS.pickupHigh, 0.5, 1.7)
	end)
end

-- FP5 item 105: clear recharge chime when Ablative Plating comes back
-- online every 1,000m (bright ping + soft shield shimmer).
function AudioController.playAblativeRecharge()
	playOneShot(AudioController.SOUND_IDS.gateChime, 0.5, 1.25)
	task.delay(0.08, function()
		playOneShot(AudioController.SOUND_IDS.pickupHigh, 0.4, 1.35)
	end)
end

-- FP5 item 39: launch-boost timing sting.
function AudioController.playLaunchBoost()
	playOneShot(AudioController.SOUND_IDS.pickupHigh, 0.55, 1.8)
end

-- FP5 item 56: creaking-groan support-snap -- a low wood groan now and
-- a deeper settling groan 0.12s later, synced to the slab's hang time.
function AudioController.playSupportCreak()
	playOneShot(AudioController.SOUND_IDS.woodImpact, 0.5, 0.5)
	task.delay(0.12, function()
		playOneShot(AudioController.SOUND_IDS.woodImpact, 0.45, 0.36)
	end)
end

-- Fix Pass 4 row 25: celebratory purchase chime (bright gate chime + pickup).
function AudioController.playPurchaseChime()
	playOneShot(AudioController.SOUND_IDS.gateChime, 0.6, 1.45)
	playOneShot(AudioController.SOUND_IDS.pickup, 0.45, 1.6)
end

function AudioController.playOdometerTick()
	playOneShot(AudioController.SOUND_IDS.odometerTick, 0.25, 1.4)
end

-- FP4 row 89: podium fanfare -- trumpet-style blast for 1st place, a punchy
-- upbeat chord for 2nd/3rd.
function AudioController.playPodiumFanfare(rank: number?)
	if rank == 1 then
		playOneShot(AudioController.SOUND_IDS.gateChime, 0.7, 1.8)
		playOneShot(AudioController.SOUND_IDS.pickup, 0.55, 1.9)
		task.delay(0.12, function()
			playOneShot(AudioController.SOUND_IDS.gateChime, 0.6, 2.1)
		end)
	elseif rank == 2 or rank == 3 then
		playOneShot(AudioController.SOUND_IDS.gateChime, 0.55, 1.35)
		playOneShot(AudioController.SOUND_IDS.pickup, 0.5, 1.55)
	end
end

-- FP4 rows 193/198: PLAY SOUND for a horn/thruster cosmetic preview (and
-- the equipped-pack ignition blast). Respects the SFX mute like every
-- other one-shot; multi-pulse packs repeat on a short delay.
function AudioController.playCosmeticPreview(cosmeticId: string)
	if sfxMuted then
		return
	end
	-- Shatter packs demo with the explosion row instead of a horn.
	if
		CosmeticShop.AUDIO_VISUALS[cosmeticId] == nil
		and CosmeticShop.SHATTER_VISUALS[cosmeticId] ~= nil
	then
		playOneShot(AudioController.SOUND_IDS.explosion, 0.65, 0.9)
		return
	end
	local vis = CosmeticShop.audioVisual(cosmeticId)
	local soundId = AudioController.SOUND_IDS[vis.soundKey]
	if type(soundId) ~= "string" then
		soundId = AudioController.SOUND_IDS.hornAirhorn
	end
	for pulse = 1, math.clamp(math.floor(vis.pulses), 1, 3) do
		local delaySec = (pulse - 1) * 0.22
		if delaySec <= 0.01 then
			playOneShot(soundId, vis.volume, vis.pitch)
		else
			task.delay(delaySec, function()
				playOneShot(soundId, vis.volume, vis.pitch)
			end)
		end
	end
end

-- FP5 item 193: set by ClientBootstrap from the run-start payload.
function AudioController.setEquippedAudioFX(fxId: string)
	equippedAudioFxId = fxId
end

-- FP5 item 193: custom Chain Level-Up stinger per equipped Audio Pack
-- (Sci-Fi synth arpeggio, Airhorn brass stabs, Jet whoosh, Train whistle).
function AudioController.playChainLevelUp(chainMult: number)
	if sfxMuted then
		return
	end
	if equippedAudioFxId == "" then
		playPattern(AudioDesign.chainChimePattern(chainMult), "SFX")
		return
	end
	local stinger = CosmeticShop.chainStinger(equippedAudioFxId, chainMult)
	for _, note in stinger.notes do
		local soundId = AudioController.SOUND_IDS[note.soundKey]
		if type(soundId) ~= "string" then
			soundId = AudioController.SOUND_IDS.gateChime
		end
		if note.delaySeconds <= 0.01 then
			playOneShot(soundId, note.volume, note.pitch)
		else
			task.delay(note.delaySeconds, function()
				playOneShot(soundId, note.volume, note.pitch)
			end)
		end
	end
end

-- FP5 item 130: Blitz final-stretch heartbeat (double thump per second).
function AudioController.playBlitzHeartbeat()
	if sfxMuted then
		return
	end
	playOneShot(AudioController.SOUND_IDS.odometerTick, 0.7, 0.55)
	task.delay(0.16, function()
		playOneShot(AudioController.SOUND_IDS.odometerTick, 0.55, 0.45)
	end)
end

-- FP5 item 130: sprint finish fireworks pops (staggered bursts).
function AudioController.playFinishFireworks()
	if sfxMuted then
		return
	end
	for burstIdx = 1, 5 do
		local delaySec = (burstIdx - 1) * 0.18
		local pitch = 0.7 + burstIdx * 0.12
		if delaySec > 0.01 then
			task.delay(delaySec, function()
				playOneShot(AudioController.SOUND_IDS.explosion, 0.35, pitch)
			end)
		else
			playOneShot(AudioController.SOUND_IDS.explosion, 0.35, pitch)
		end
	end
end

-- FP5 items 128/129: FIRST BLOOD / TEAM ASSIST bonus sting.
function AudioController.playRaceBonus()
	playOneShot(AudioController.SOUND_IDS.gateChime, 0.6, 1.6)
	task.delay(0.08, function()
		playOneShot(AudioController.SOUND_IDS.pickupHigh, 0.5, 1.9)
	end)
end

-- FP5 item 299: Roblox Esc-menu duck for every flight loop.
function AudioController.setMenuOpen(open: boolean)
	menuOpen = open == true
	if menuOpen then
		if thrusterSound ~= nil then
			thrusterSound.Volume = 0
		end
		if windSound ~= nil then
			windSound.Volume = 0
		end
		if sputterSound ~= nil then
			sputterSound.Volume = 0
		end
		if updraftLoopSound ~= nil then
			updraftLoopSound.Volume = 0
		end
	end
end

function AudioController.isMenuOpen(): boolean
	return menuOpen
end

-- FP5 item 296: continuous wind-chime loop while riding an updraft.
function AudioController.setUpdraftLoop(active: boolean)
	if active and inFlight and not sfxMuted and not menuOpen then
		if updraftLoopSound == nil then
			local loopSound =
				makeSound("UpdraftLoop", AudioController.SOUND_IDS.updraftWhoosh, true, 0.3, "SFX")
			loopSound.PlaybackSpeed = PickupJuice.UPDRAFT_WHOOSH_PITCH
			updraftLoopSound = loopSound
		end
		if updraftLoopSound ~= nil then
			updraftLoopSound.Volume = 0.3
			if not updraftLoopSound.IsPlaying then
				pcall(function()
					updraftLoopSound:Play()
				end)
			end
		end
	else
		if updraftLoopSound ~= nil then
			updraftLoopSound.Volume = 0
			pcall(function()
				updraftLoopSound:Stop()
			end)
		end
	end
end

-- FP5 item 278: Doppler whoosh-by with a falling pitch sweep.
function AudioController.playDopplerWhoosh(speed: number?)
	local sweep = AudioDesign.dopplerPitchSweep(speed or 130)
	local s = makeSound("DopplerWhoosh", AudioController.SOUND_IDS.windLoop, false, 0.6, "SFX")
	s.PlaybackSpeed = sweep.startsAt
	pcall(function()
		s:Play()
	end)
	local tween = TweenService:Create(
		s,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ PlaybackSpeed = sweep.endsAt }
	)
	tween:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(2.0, function()
		if s.Parent ~= nil then
			s:Destroy()
		end
	end)
end

-- FP5 item 291: one spatial one-shot anchored at a world position.
local function playSpatialOneShot(
	worldPos: Vector3,
	soundId: string,
	volume: number,
	pitch: number,
	kind: string
)
	if sfxMuted then
		return
	end
	local rolloff = AudioDesign.spatialRolloff(kind)
	local host = Instance.new("Part")
	host.Name = "SpatialAudioHost"
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.CanTouch = false
	host.CastShadow = false
	host.Transparency = 1
	host.Size = Vector3.new(1, 1, 1)
	host.CFrame = CFrame.new(worldPos)
	host.Parent = Workspace
	local s = Instance.new("Sound")
	s.Name = "SpatialOneShot"
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.RollOffMinDistance = rolloff.minDistance
	s.RollOffMaxDistance = rolloff.maxDistance
	local sfxGroup = soundGroups.SFX
	if sfxGroup ~= nil then
		s.SoundGroup = sfxGroup
	end
	s.Parent = host
	pcall(function()
		s:Play()
	end)
	task.delay(3.0, function()
		if host.Parent ~= nil then
			host:Destroy()
		end
	end)
end

-- FP5 item 291: hub-pad launch heard in 3D from the pad itself.
function AudioController.playHubPadLaunch(worldPos: Vector3)
	playSpatialOneShot(worldPos, AudioController.SOUND_IDS.thrusterLoop, 0.75, 0.6, "padLaunch")
end

-- FP5 items 291/292: hub fireworks heard in 3D over the podium.
function AudioController.playSpatialFireworks()
	for _, pos in
		{
			Vector3.new(-12, 22, -20),
			Vector3.new(0, 26, -24),
			Vector3.new(12, 22, -20),
		}
	do
		playSpatialOneShot(pos, AudioController.SOUND_IDS.explosion, 0.5, 0.9, "fireworks")
	end
end

-- FP5 item 282: downward power-down tone on chain drop.
function AudioController.playChainPowerDown()
	playPattern(AudioDesign.chainDropPattern(), "SFX")
end

-- FP5 items 283/284: air-brake hiss, steam-vent beep, capacitor-ready chime.
function AudioController.playAirBrakeHiss()
	playPattern(AudioDesign.airBrakeHissPattern(), "SFX")
end

function AudioController.playSteamVentBeep()
	playPattern(AudioDesign.steamVentPattern(), "SFX")
end

function AudioController.playCapacitorReady()
	playOneShot(AudioController.SOUND_IDS.pickupHigh, 0.42, 1.7)
	task.delay(0.07, function()
		playOneShot(AudioController.SOUND_IDS.odometerTick, 0.36, 1.9, "UI")
	end)
end

-- FP5 item 286: Ignition Roar + Clamps Releasing on the 1s pad takeoff.
function AudioController.playLaunchIgnition()
	playPattern(AudioDesign.launchIgnitionPattern(), "SFX")
end

-- FP5 item 287: UI micro-sounds.
function AudioController.playTabClick()
	playPattern(AudioDesign.tabClickPattern(), "UI")
end

function AudioController.playBoltOn()
	playPattern(AudioDesign.boltOnPattern(), "SFX")
	AudioController.playPurchaseChime()
end

function AudioController.playRubbleCascadeTick()
	cascadeTick += 1
	playOneShot(
		AudioController.SOUND_IDS.pickupHigh,
		0.3,
		AudioDesign.cascadePitch(cascadeTick),
		"UI"
	)
end

function AudioController.resetRubbleCascade()
	cascadeTick = 0
end

function AudioController.playTierUnlockChord()
	playPattern(AudioDesign.tierUnlockChordPattern(), "SFX")
end

-- FP5 item 288: once-per-crossing Low Hull double-chirp.
function AudioController.playLowHullAlarm()
	playPattern(AudioDesign.lowHullAlarmPattern(), "SFX")
end

-- FP5 item 292: crowd-cheer / horn fanfare for a Server Frenzy.
function AudioController.playFrenzyFanfare()
	playPattern(AudioDesign.frenzyFanfarePattern(), "SFX")
	AudioController.playSpatialFireworks()
end

-- FP5 item 295: magnetic zip on Fuel/Shield snap-in (score rings plain).
function AudioController.playMagnetZip(kind: string)
	playPattern(AudioDesign.magnetZipPattern(kind), "SFX")
end

-- FP5 item 297: clang + ricochet ping banking off stone/steel.
function AudioController.playRicochetClang()
	playPattern(AudioDesign.ricochetClangPattern(), "SFX")
end

-- FP5 item 298: crash boom + settling rubble over the 0.6s wreck beat.
function AudioController.playCrashBoom()
	playPattern(AudioDesign.crashBoomPattern(), "SFX")
end

-- FP5 items 290/300: group readiness + the shipped-SoundId licence audit.
function AudioController.areSoundGroupsReady(): boolean
	return soundGroups.Music ~= nil
		and soundGroups.SFX ~= nil
		and soundGroups.UI ~= nil
		and soundGroups.Ambience ~= nil
end

function AudioController.auditSoundIds(): AudioDesign.SoundAudit
	local ids: { string } = {}
	local shipped: { [string]: string } = AudioController.SOUND_IDS
	for _, id in shipped do
		table.insert(ids, id)
	end
	return AudioDesign.auditSoundIds(ids)
end

return AudioController
