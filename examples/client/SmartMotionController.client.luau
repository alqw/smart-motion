-- Client: sends input + drives bones locally (Bone.Transform doesn't replicate
-- from server, so each client must animate bones themselves).
--
-- Place this LocalScript in StarterPlayer.StarterPlayerScripts. Pairs with the
-- Script in examples/server/ and a RemoteEvent "SmartMotionToggle" in ReplicatedStorage.

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

-- ⚙️ НАСТРОЙ под свою игру (должно совпадать с серверным скриптом) ------------
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
local NPC_NAME = "observer"
local animId = "rbxassetid://124447995685765"
-- ---------------------------------------------------------------------------

local RemoteEvent = ReplicatedStorage:WaitForChild("SmartMotionToggle")
local npc = Workspace:WaitForChild(NPC_NAME)

SmartMotion.preload(animId)

-- Warmup: run BoneDrive briefly so first user-triggered Play doesn't hitch on
-- bone instance lookups, skinning init, animator state. Hidden via
-- LocalTransparencyModifier (only this client's view, doesn't replicate).
task.spawn(function()
	repeat task.wait() until npc:FindFirstChild("HumanoidRootPart")
	local hrp = npc.HumanoidRootPart
	local savedLocalT = hrp.LocalTransparencyModifier
	hrp.LocalTransparencyModifier = 1  -- hide locally during warmup

	local warmup = SmartMotion.new(npc, animId, {
		Mode = "BoneDrive",
		RootBone = "",
		DisableMovement = false,
	})
	warmup:Play()
	task.wait(0.1)
	warmup:Destroy()

	hrp.LocalTransparencyModifier = savedLocalT  -- restore visibility
	print("[Client] SmartMotion warmup complete (hidden)")
end)

local boneMotion: any = nil

UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
	if gameProcessedEvent then return end
	if input.KeyCode == Enum.KeyCode.E then
		RemoteEvent:FireServer("full")     -- full: bones + HRP root motion
	elseif input.KeyCode == Enum.KeyCode.Q then
		RemoteEvent:FireServer("inplace")  -- in-place: only bones, HRP stays put
	end
end)

-- Server tells us when to start/stop BoneDrive locally.
-- 'mode' tells us which root-bone behavior to use:
--   "full"    → server RootMotion handles HRP/Hips, we skip Hips (no double-spin)
--   "inplace" → server doesn't move HRP, we drive ALL bones (Hips bobbing visible)
-- 'mode' decides if BoneDrive should drive Hips translation or skip it:
--   "full"    → server runs HRP RootMotion (translates HRP). We skip Hips
--              TRANSLATION on bones (rotation still applied) to avoid double.
--   "inplace" → server doesn't move HRP. We drive ALL bones fully (including
--              Hips translation) so body climbs/bobbs visually but stays put.
RemoteEvent.OnClientEvent:Connect(function(action, mode)
	if action == "start" then
		if boneMotion then boneMotion:Destroy() end
		local rootBone
		if mode == "inplace" then
			rootBone = "mixamorig:Hips"  -- empty = drive all bones including Hips translation
		else
			rootBone = "mixamorig:Hips"  -- skip Hips translation (HRP root motion handles it)
		end
		boneMotion = SmartMotion.new(npc, animId, {
			Mode = "BoneDrive",
			RootBone = rootBone,
			DisableMovement = false,
		})
		boneMotion:Play()
		print("[Client] BoneDrive started, mode=" .. tostring(mode))
	elseif action == "stop" then
		if boneMotion then
			boneMotion:Destroy()
			boneMotion = nil
		end
		print("[Client] BoneDrive stopped")
	end
end)
