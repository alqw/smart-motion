-- Server-side handler: HRP root motion (translation) when not in in-place mode.
-- Bone animation is done client-side because Bone.Transform doesn't replicate
-- from server to clients in Roblox. Each client runs its own BoneDrive locally.
--
-- Two modes for side-by-side comparison:
--   E key (mode = "full")     → full root motion: bones + HRP physically moves
--   Q key (mode = "inplace")  → bones only: character dances in place, HRP doesn't move
--
-- Place this Script in ServerScriptService. Pairs with the LocalScript in
-- examples/client/ and a RemoteEvent named "SmartMotionToggle" in ReplicatedStorage.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

-- ⚙️ CONFIGURE for your game -------------------------------------------------
-- 1. Where the SmartMotion package is installed (via Wally → ReplicatedStorage.Packages).
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
-- 2. The name of the NPC model in Workspace to animate.
local NPC_NAME = "observer"
-- 3. The animation AssetId (for root motion — already has baked SM markers, see docs/WORKFLOW.md).
local animId = "rbxassetid://124447995685765"
-- ---------------------------------------------------------------------------

local RemoteEvent = ReplicatedStorage:WaitForChild("SmartMotionToggle")
local npc = Workspace:WaitForChild(NPC_NAME)

SmartMotion.preload(animId)

-- Warmup: load animator track + warm caches without moving HRP visibly.
-- InPlace mode just plays the AnimationTrack (no HRP root motion loop).
-- For broken-bone-animator rigs (Mixamo skinned mesh), nothing visible happens.
do
	local warmup = SmartMotion.new(npc, animId, { Mode = "InPlace" })
	warmup:Play()
	task.wait(0.05)
	warmup:Destroy()
	print("[Server] SmartMotion warmup complete")
end

local currentMotion: any = nil
local currentMode: string? = nil

local function stop()
	if currentMotion then
		currentMotion:Destroy()
		currentMotion = nil
	end
	-- HRP stays wherever animation ended. Next start begins from current pos.
	currentMode = nil
	RemoteEvent:FireAllClients("stop")
	print("[Server] motion stopped")
end

local function start(mode: string)
	if currentMode then stop() end  -- always restart cleanly

	currentMode = mode
	-- Pass mode to clients so they know whether to drive the root bone or not.
	-- inplace = drive all bones (Hips included, for bobbing/dance visual)
	-- full    = skip Hips (server RootMotion handles its translation)
	RemoteEvent:FireAllClients("start", mode)

	if mode == "full" then
		-- HRP root motion + BoneDrive(skip Hips translation).
		-- HRP physically moves; bones drive rotation only on Hips.
		-- Other bones (Spine, legs, arms) drive full pose around moving HRP.
		-- Visual = identical to Animation Editor preview, no double-counting.
		currentMotion = SmartMotion.new(npc, animId, {
			Mode = "RootMotion",
			RotationMode = "None",
			LockY = false,
			AnchorRoot = true,
			DisableMovement = true,
		})
		currentMotion:Play()
		currentMotion.Finished:Connect(function() stop() end)
		print("[Server] FULL mode: HRP root motion + BoneDrive (Hips translation excluded) on clients")
	elseif mode == "inplace" then
		-- Server does NOTHING with HRP. Character dances in place via BoneDrive.
		-- We schedule a stop after the animation length so clients sync.
		local seq = game:GetService("KeyframeSequenceProvider"):GetKeyframeSequenceAsync(animId)
		local duration = 0
		for _, kf in ipairs(seq:GetKeyframes()) do
			if kf.Time > duration then duration = kf.Time end
		end
		task.delay(duration + 0.1, function()
			if currentMode == "inplace" then stop() end
		end)
		print("[Server] INPLACE mode: BoneDrive only, HRP stays put")
	end
end

RemoteEvent.OnServerEvent:Connect(function(player, mode)
	if currentMode then
		stop()
	else
		start(mode or "full")
	end
end)

print("[Server] SmartMotionRunner ready. E = full root motion, Q = in-place only")
