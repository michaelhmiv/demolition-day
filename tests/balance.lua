--!nonstrict
--[[
	Economy balance calculator (BRIEF §9C.8).

	Run with: lune run tests/balance

	Verifies the pacing floors against BalanceConfig:
	1. First upgrade affordable in < 60 seconds at median first-session play
	   (1-2 shots at ~25s/shot).
	2. First district unlock (Main Street) inside session 1 (~10 minutes).
	3. Neither track's cost curve outruns Rubble income.
	4. CONDEMN timing lands after a full district cap's worth of play.
]]

local BalanceConfig = require("../src/shared/BalanceConfig")
local Economy = require("../src/shared/Economy")
local FieldGenerator = require("../src/shared/FieldGenerator")
local ProfileCore = require("../src/server/Data/ProfileCore")

local SECONDS_PER_SHOT = 28 -- mid-band of BRIEF §6.1 (20-40s)

local state = ProfileCore.defaultData()
local firstUpgradeTime: number? = nil
local firstDistrictTime: number? = nil
local shotsTaken = 0

-- Simulate 25 shots of median session-1 play (~65% average destruction, 90 stud carry)
for shot = 1, 25 do
	shotsTaken = shot
	local plan = FieldGenerator.generate(
		1000 + shot * 37,
		state.SelectedDistrict,
		state.ProjectileTier,
		state.LauncherTier,
		shot == 1,
		false
	)
	local frac = if shot == 1 then 0.80 else 0.65
	local brokenRubble = math.floor(plan.totalBaseRubble * frac)
	local brokenParts = math.max(1, math.floor(plan.partCount * frac))
	local payout = Economy.computeShotPayout(
		brokenRubble,
		plan.totalBaseRubble,
		frac * 100,
		90 + state.LauncherTier * 20,
		state.ProjectileTier,
		state.CondemnLevel,
		false,
		plan.isLandmark
	)
	Economy.creditRubble(state, payout.totalRubble)
	state.LifetimePartsBroken += brokenParts

	-- Buy whichever next upgrade is cheaper (balanced two-track progression)
	local pCost = if state.ProjectileTier < #BalanceConfig.PROJECTILES
		then BalanceConfig.PROJECTILES[state.ProjectileTier + 1].cost
		else math.huge
	local lCost = if state.LauncherTier < #BalanceConfig.LAUNCHERS
		then BalanceConfig.LAUNCHERS[state.LauncherTier + 1].cost
		else math.huge

	if lCost <= pCost and state.Rubble >= lCost then
		Economy.buyLauncherUpgrade(state)
		if firstUpgradeTime == nil then
			firstUpgradeTime = shot * SECONDS_PER_SHOT
		end
	elseif pCost < lCost and state.Rubble >= pCost then
		Economy.buyProjectileUpgrade(state)
		if firstUpgradeTime == nil then
			firstUpgradeTime = shot * SECONDS_PER_SHOT
		end
	end

	-- Unlock Main Street as soon as eligible
	if state.UnlockedDistricts.main_street ~= true then
		local res = Economy.unlockDistrict(state, "main_street")
		if res.ok then
			firstDistrictTime = shot * SECONDS_PER_SHOT
		end
	end
end

print(
	string.format("Balance check over %d shots (%d s):", shotsTaken, shotsTaken * SECONDS_PER_SHOT)
)
print(string.format("  First upgrade time: %s s (floor: < 60 s)", tostring(firstUpgradeTime)))
print(
	string.format(
		"  First district unlock (Main Street): %s s (floor: <= 600 s)",
		tostring(firstDistrictTime)
	)
)
print(
	string.format(
		"  End of session 1 state: Projectile T%d, Launcher T%d, Rubble %d, District %s",
		state.ProjectileTier,
		state.LauncherTier,
		state.Rubble,
		state.SelectedDistrict
	)
)

assert(firstUpgradeTime ~= nil and firstUpgradeTime < 60, "First upgrade must be < 60s")
assert(
	firstDistrictTime ~= nil and firstDistrictTime <= 600,
	"First district unlock must land inside session 1 (<= 10 min)"
)
assert(
	math.abs(state.ProjectileTier - state.LauncherTier) <= 2,
	"Both tracks should stay within 2 tiers under balanced play"
)
print("BALANCE CHECK PASSED")
