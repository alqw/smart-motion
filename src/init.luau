--!strict
-- ============================================================================
-- SmartMotion — public façade
-- Usage:
--   local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
--
--   local motion = SmartMotion.new(character, animationOrId, {
--       Mode = "Auto",            -- "Auto" | "InPlace" | "RootMotion"
--       Power = 1,
--       UseRotation = true,
--       AnchorRoot = false,
--       DisableMovement = true,
--       UpdateStep = "Heartbeat", -- or "RenderStepped"
--   })
--   motion:Play()           -- non-blocking
--   motion:Play(1.5, true)  -- with speed, blocks until finished
--   motion:Stop()
--   motion:Destroy()
-- ============================================================================

local Player = require(script.Player)
local RigAdapter = require(script.RigAdapter)
local MarkerCodec = require(script.MarkerCodec)

local SmartMotion = {}

SmartMotion.Baker = require(script.Baker)
SmartMotion.Sampling = require(script.MotionSampling)
SmartMotion.MarkerCodec = MarkerCodec
SmartMotion.RigAdapter = RigAdapter

local AnimationStorage: { [string]: Animation } = {}

local function resolveAnimation(input: Animation | string): Animation
	if typeof(input) == "Instance" and input:IsA("Animation") then return input end
	if type(input) == "string" then
		local cached = AnimationStorage[input]
		if cached then return cached end
		local a = Instance.new("Animation")
		a.AnimationId = input
		AnimationStorage[input] = a
		return a
	end
	error("SmartMotion: expected Animation Instance or asset id string, got " .. typeof(input))
end

function SmartMotion.new(
	adornee: Instance,
	animation: Animation | string,
	settings: Player.Settings?
)
	return Player.new(adornee, resolveAnimation(animation), settings)
end

function SmartMotion.hasRootMotion(animation: Animation | string): boolean
	local anim = resolveAnimation(animation)
	return #Player.loadMarkers(anim.AnimationId) > 0
end

function SmartMotion.preload(animation: Animation | string)
	local anim = resolveAnimation(animation)
	Player.loadMarkers(anim.AnimationId)
	Player.loadBoneData(anim.AnimationId) -- also preload bone pose data for BoneDrive
end

return SmartMotion
