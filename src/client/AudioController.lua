--!strict
--[[
	AudioController — dynamic flight & demolition audio engine (#36, #66, #85-#90).

	Uses Roblox built-in client sounds (`rbxasset://sounds/...`) so zero
	third-party asset permission errors occur in-engine, with dynamic pitch,
	volume, pentatonic chain escalation (#88), explosion ducking (#90), and
	single-table swap-in for custom Creator Hub audio IDs.
]]

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CosmeticShop = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CosmeticShop"))
local PickupJuice = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PickupJuice"))
local HubLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HubLayout"))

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

local function makeSound(name: string, id: string, looped: boolean, volume: number): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Looped = looped
	s.Volume = volume
	if audioFolder ~= nil then
		s.Parent = audioFolder
	else
		s.Parent = SoundService
	end
	return s
end

-- FP5 item 175: hub music mix is calmer/groovier than the flight mix;
-- setInFlight crossfades the shared BGM loop between the two mixes.
local function crossfadeBgm(targetVolume: number, targetSpeed: number)
	if bgmSound == nil or musicMuted then
		return
	end
	local mix = HubLayout.HUB_MUSIC_MIX
	local bgm: Sound = bgmSound
	local fromVol = bgm.Volume
	local fromSpeed = bgm.PlaybackSpeed
	local steps = math.max(1, math.floor(mix.crossfadeSeconds / 0.1))
	task.spawn(function()
		for stepIdx = 1, steps do
			task.wait(0.1)
			if musicMuted then
				return
			end
			local frac = stepIdx / steps
			bgm.Volume = fromVol + (targetVolume - fromVol) * frac
			bgm.PlaybackSpeed = fromSpeed + (targetSpeed - fromSpeed) * frac
		end
	end)
end

function AudioController.init()
	if audioFolder ~= nil then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "DemolitionAudio"
	folder.Parent = SoundService
	audioFolder = folder

	thrusterSound = makeSound("ThrusterLoop", AudioController.SOUND_IDS.thrusterLoop, true, 0)
	windSound = makeSound("WindLoop", AudioController.SOUND_IDS.windLoop, true, 0)
	sputterSound = makeSound("SputterLoop", AudioController.SOUND_IDS.sputter, true, 0)
	bgmSound = makeSound(
		"ArcadeBGM",
		AudioController.SOUND_IDS.bgmLoop,
		true,
		HubLayout.HUB_MUSIC_MIX.hubVolume
	)
	-- Row 153: low hydraulic hum under the hub ambience.
	hubHumSound = makeSound("HubHumLoop", AudioController.SOUND_IDS.thrusterLoop, true, 0)
	if hubHumSound ~= nil then
		hubHumSound.PlaybackSpeed = 0.42
	end

	if bgmSound ~= nil and not musicMuted then
		bgmSound.PlaybackSpeed = HubLayout.HUB_MUSIC_MIX.hubPlaybackSpeed
		pcall(function()
			bgmSound:Play()
		end)
	end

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
					0.08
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
	if bgmSound ~= nil then
		local mix = HubLayout.HUB_MUSIC_MIX
		bgmSound.Volume = if musicMuted
			then 0
			elseif inFlight then mix.flightVolume
			else mix.hubVolume
		bgmSound.PlaybackSpeed = if inFlight then mix.flightPlaybackSpeed else mix.hubPlaybackSpeed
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
			HubLayout.HUB_MUSIC_MIX.flightVolume,
			HubLayout.HUB_MUSIC_MIX.flightPlaybackSpeed
		)
		if hubHumSound ~= nil then
			hubHumSound.Volume = 0
		end
		if thrusterSound ~= nil and not sfxMuted then
			thrusterSound.Volume = 0.28
			thrusterSound.PlaybackSpeed = 1.0
			if not thrusterSound.IsPlaying then
				pcall(function()
					thrusterSound:Play()
				end)
			end
		end
		if windSound ~= nil and not sfxMuted then
			windSound.Volume = 0.14
			windSound.PlaybackSpeed = 0.9
			if not windSound.IsPlaying then
				pcall(function()
					windSound:Play()
				end)
			end
		end
	else
		crossfadeBgm(HubLayout.HUB_MUSIC_MIX.hubVolume, HubLayout.HUB_MUSIC_MIX.hubPlaybackSpeed)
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
	end
end

-- Continuously scales thruster (#85), wind (#86), sputter (#89), and BGM ducking/intensity (#90)
function AudioController.updateFlight(
	speed: number,
	airBrake: boolean,
	sputterActive: boolean,
	chainMult: number,
	throttleNorm: number?
)
	if not inFlight or sfxMuted then
		return
	end
	local speedNorm = math.clamp((speed - 25) / 85, 0, 1.3)
	-- FP4 row 227: holding high throttle adds a turbine pitch rise on
	-- top of the speed-based pitch (afterburner whine).
	local afterburnerBoost = 0
	if throttleNorm ~= nil and throttleNorm > 1.15 and not airBrake then
		afterburnerBoost = 0.28
	end
	if thrusterSound ~= nil then
		if airBrake then
			thrusterSound.Volume = 0.10
		else
			thrusterSound.Volume = 0.22 + speedNorm * 0.28 + afterburnerBoost * 0.3
		end
		-- Row 298: pitch tracks throttle speed, drops sharply on air-brake.
		thrusterSound.PlaybackSpeed = PickupJuice.thrusterPitch(speedNorm, airBrake)
			+ if airBrake then 0 else afterburnerBoost
	end

	if windSound ~= nil then
		windSound.Volume = math.clamp(speedNorm * 0.28, 0.04, 0.36)
		windSound.PlaybackSpeed = PickupJuice.windPitch(speedNorm, airBrake)
	end

	if sputterSound ~= nil then
		if sputterActive then
			local cough = (math.floor(os.clock() * 9) % 2 == 0)
			sputterSound.Volume = if cough then 0.38 else 0.04
			sputterSound.PlaybackSpeed = 0.65
			if not sputterSound.IsPlaying then
				pcall(function()
					sputterSound:Play()
				end)
			end
		else
			sputterSound.Volume = 0
		end
	end

	if bgmSound ~= nil and not musicMuted then
		local now = os.clock()
		local baseVol = if now < duckUntil then 0.08 else HubLayout.HUB_MUSIC_MIX.flightVolume
		bgmSound.Volume = baseVol
		bgmSound.PlaybackSpeed = 1.0 + math.clamp((chainMult - 1) * 0.035, 0, 0.14)
	end
end

local function playOneShot(id: string, volume: number, pitch: number)
	if sfxMuted then
		return
	end
	local s = makeSound("OneShot", id, false, volume)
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

-- Fix Pass 4 row 112: crisp UI click fired by UiTheme's press-bounce hook.
function AudioController.playUiClick()
	if sfxMuted then
		return
	end
	playOneShot(AudioController.SOUND_IDS.odometerTick, 0.3, 1.25)
end

-- Material-specific impact SFX (#87) + pentatonic chain pitch escalation (#88)
function AudioController.playImpact(
	materialId: string,
	chainMult: number,
	isExplosive: boolean,
	isCore: boolean
)
	-- Rows 296/297: pentatonic chain pitch x distinct per-material base.
	local pitchMult = PickupJuice.chainPitch(chainMult)
	if isExplosive then
		duckUntil = os.clock() + 0.9
		playOneShot(AudioController.SOUND_IDS.explosion, 0.72, 0.85)
		return
	end
	local matAudio = PickupJuice.materialAudio(materialId)
	local soundId = AudioController.SOUND_IDS[matAudio.soundKey]
	if type(soundId) ~= "string" then
		soundId = AudioController.SOUND_IDS.woodImpact
	end
	playOneShot(soundId, matAudio.volume, matAudio.basePitch * pitchMult)
	if isCore then
		duckUntil = os.clock() + 0.6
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

-- Row 283: wind-whoosh when entering an updraft column.
function AudioController.playUpdraftWhoosh()
	playOneShot(AudioController.SOUND_IDS.updraftWhoosh, 0.5, PickupJuice.UPDRAFT_WHOOSH_PITCH)
end

function AudioController.playGateShatter()
	playOneShot(AudioController.SOUND_IDS.gateChime, 0.55, 1.2)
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

return AudioController
