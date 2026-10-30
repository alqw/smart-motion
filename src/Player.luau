--!strict
-- ============================================================================
-- SmartMotion / Player
-- RootMotion uses CFrame:Lerp (quaternion slerp internally) — no gimbal lock,
-- no Euler decomposition, accurate even for full-spin animations.
-- ============================================================================

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local RunService = game:GetService("RunService")

local MarkerCodec = require(script.Parent.MarkerCodec)
local BoneLayers = require(script.Parent.BoneLayers)
local RigAdapter = require(script.Parent.RigAdapter)
local Sampling = require(script.Parent.MotionSampling)

type RawMarker = {
	Time: number,
	Offset: CFrame,
}

export type Mode = "Auto" | "InPlace" | "RootMotion" | "BoneDrive" | "Both"
export type Step = "Heartbeat" | "RenderStepped" | "Stepped"

export type RotationMode = "PerFrame" | "Smooth" | "None"

export type Settings = {
	JointMask: { [string]: boolean }?,
	LayerWeight: number?,
	MotionData: any?,
	Mode: Mode?,
	Power: number?,
	Looped: boolean?,
	FadeIn: number?,
	FadeOut: number?,
	Priority: Enum.AnimationPriority?,
	AnchorRoot: boolean?,
	DisableMovement: boolean?,
	UseRotation: boolean?, -- DEPRECATED, use RotationMode instead. false = same as RotationMode="None"
	RotationMode: RotationMode?, -- "PerFrame" (every marker), "Smooth" (lerp identity→net), "None"
	RotationScale: number?, -- 0..1 multiplier on rotation magnitude. default 1
	LockY: boolean?, -- zero vertical delta so character stays on floor
	UpdateStep: Step?,
	YOffset: number?,
	RootBone: string?, -- BoneDrive: this bone's TRANSLATION is handled by HRP root motion.
	--   Only its ROTATION is applied to the bone (rotation isn't doubled).
	--   Default "mixamorig:Hips" for Mixamo. Set to "" to fully drive all bones.
}

local RootOwners = {}
local Player = {}
Player.__index = Player

local SequenceCache: { [string]: KeyframeSequence } = {}
local MarkersCache: { [string]: { RawMarker } } = {}
local LoadingFlags: { [string]: boolean } = {}

local FETCH_ATTEMPTS = 3
local FETCH_BACKOFF = { 0.1, 0.2 }

local function fetchSequence(animationId: string): KeyframeSequence?
	if SequenceCache[animationId] then return SequenceCache[animationId] end
	while LoadingFlags[animationId] do
		task.wait()
	end
	if SequenceCache[animationId] then return SequenceCache[animationId] end

	LoadingFlags[animationId] = true
	local result: KeyframeSequence? = nil
	for attempt = 1, FETCH_ATTEMPTS do
		local ok, seq = pcall(
			function() return KeyframeSequenceProvider:GetKeyframeSequenceAsync(animationId) end
		)
		if ok and seq then
			result = seq :: KeyframeSequence
			break
		end
		if attempt < FETCH_ATTEMPTS then task.wait(FETCH_BACKOFF[attempt] or 0.2) end
	end
	LoadingFlags[animationId] = nil

	if result then SequenceCache[animationId] = result end
	return result
end

local function extractMarkers(seq: KeyframeSequence): { RawMarker }
	local frames = seq:GetKeyframes()
	table.sort(frames, function(a, b) return a.Time < b.Time end)

	local out: { RawMarker } = {}
	for _, kf in ipairs(frames) do
		local m = MarkerCodec.decode(kf.Name)
		if m then table.insert(out, { Time = kf.Time, Offset = m.Offset }) end
	end
	return out
end

function Player.loadMarkers(animationId: string): { RawMarker }
	local cached = MarkersCache[animationId]
	if cached then return cached end

	local seq = fetchSequence(animationId)
	local markers = if seq then extractMarkers(seq) else {}
	MarkersCache[animationId] = markers
	if #markers > 0 then
		print(string.format("Loaded %d SM markers from %s", #markers, animationId))
	end
	return markers
end

-- Returns the (relative) HRP delta the root bone ends up applying at the very
-- end of the animation. Used by callers who let BoneDrive run with the root
-- bone included and want to snap HRP to the final visual position afterwards.
function Player.getRootBoneEndDelta(animationId: string, rootBoneName: string?): CFrame
	rootBoneName = rootBoneName or "mixamorig:Hips"
	-- Parse inline here (avoids a loadAllBonePoses dependency cycle).
	local seq = fetchSequence(animationId)
	if not seq then return CFrame.new() end

	local first, last
	local firstT, lastT = math.huge, -math.huge
	for _, kf in ipairs(seq:GetKeyframes()) do
		local function search(parent)
			for _, c in ipairs(parent:GetChildren()) do
				if c:IsA("Pose") then
					if c.Name == rootBoneName then return c end
					local n = search(c)
					if n then return n end
				end
			end
		end
		local p = search(kf)
		if p then
			if kf.Time < firstT then
				firstT = kf.Time
				first = p.CFrame
			end
			if kf.Time > lastT then
				lastT = kf.Time
				last = p.CFrame
			end
		end
	end
	if not first or not last then return CFrame.new() end
	return CFrame.new(last.Position - first.Position)
		* (first - first.Position):Inverse()
		* (last - last.Position)
end

-- Tracks belong to a playback instance; cached tracks share time, speed and stop state.
local function loadTrack(animator: Animator, anim: Animation): AnimationTrack
    return animator:LoadAnimation(anim)
end

local function getStepSignal(step: Step?): RBXScriptSignal
	if step == "RenderStepped" then return RunService.RenderStepped end
	if step == "Stepped" then return RunService.Stepped end
	return RunService.Heartbeat
end

function Player.new(adornee: Instance, anim: Animation, settings: Settings?)
	settings = settings or {}
	if settings.MotionData then
		-- Retain the pre-versioned local API; exported sidecars use strict v1.
		if settings.MotionData.version==nil then
			settings=table.clone(settings);local data=table.clone(settings.MotionData)
			data.version=1;data.joint_mask=table.clone(data.joint_mask or{})
			for name in data.bones or{}do if data.joint_mask[name]==nil then data.joint_mask[name]=true end end
			settings.MotionData=data
		end
		local routes={RootMotion='ROOT_MOTION',BoneDrive='BONE_DRIVE',Both='BOTH'}
		Sampling.Validate(settings.MotionData,routes[settings.Mode])
	end

	local rig = RigAdapter.fromAdornee(adornee)
	local track = loadTrack(rig.Animator, anim)
	local markers = {}
    if settings.MotionData then
        for _,m in settings.MotionData.markers or {} do table.insert(markers,{Time=m.time,Offset=CFrame.new(table.unpack(m.offset))}) end
    else markers=Player.loadMarkers(anim.AnimationId) end

	local self = setmetatable({
		Adornee = adornee,
		Animation = anim,
		Settings = settings,
		Rig = rig,
		Track = track,
		Markers = markers,
		HasRootMotion = #markers > 0,
		IsPlaying = false,
		_stopFlag = false,
		_connections = {} :: { RBXScriptConnection },
        _cleanups = {},
        _speed = 1,
        _resumeSpeed = 1,
		_finished = Instance.new("BindableEvent"),
	}, Player)

	if settings.Looped ~= nil then track.Looped = settings.Looped end
	if settings.Priority then track.Priority = settings.Priority end

	self.Finished = self._finished.Event
	return self
end

function Player:_resolveMode(): "InPlace" | "RootMotion" | "BoneDrive" | "Both"
	local mode = self.Settings.Mode or "Auto"
	if mode == "Auto" then return if self.HasRootMotion then "RootMotion" else "InPlace" end
	if mode == "RootMotion" and not self.HasRootMotion then
		print(
			string.format(
				"%s requested RootMotion but has no baked markers — falling back to InPlace",
				tostring(self.Animation.AnimationId)
			)
		)
		return "InPlace"
	end
	return mode :: any
end

local function walkPoses(parent: Instance, callback: (Pose) -> ())
	for _, child in ipairs(parent:GetChildren()) do
		if child:IsA("Pose") then
			callback(child)
			walkPoses(child, callback)
		end
	end
end

type PoseSample = { time: number, cframe: CFrame }

local BoneDataCache: { [string]: { [string]: { PoseSample } } } = {}

local function loadAllBonePoses(animationId: string): { [string]: { PoseSample } }
	local cached = BoneDataCache[animationId]
	if cached then return cached end

	local seq = fetchSequence(animationId)
	local data: { [string]: { PoseSample } } = {}
	if seq then
		for _, kf in ipairs(seq:GetKeyframes()) do
			walkPoses(kf, function(pose)
				if not data[pose.Name] then data[pose.Name] = {} end
				table.insert(data[pose.Name], { time = kf.Time, cframe = pose.CFrame })
			end)
		end
		for _, poses in pairs(data) do
			table.sort(poses, function(a, b) return a.time < b.time end)
		end
	end
	BoneDataCache[animationId] = data
	return data
end

-- Public: preload bone pose data for BoneDrive. Call once at startup alongside
-- loadMarkers so first BoneDrive playback doesn't hitch parsing 100+ keyframes.
function Player.loadBoneData(animationId: string) loadAllBonePoses(animationId) end

local function interpolatePose(poses: { PoseSample }, t: number): CFrame
	if #poses == 0 then return CFrame.new() end
	if t <= poses[1].time then return poses[1].cframe end
	if t >= poses[#poses].time then return poses[#poses].cframe end
	for i = 1, #poses - 1 do
		local p0, p1 = poses[i], poses[i + 1]
		if t >= p0.time and t <= p1.time then
			local span = p1.time - p0.time
			local alpha = if span > 0 then (t - p0.time) / span else 0
			return p0.cframe:Lerp(p1.cframe, alpha)
		end
	end
	return poses[#poses].cframe
end

local function findSpan(markers: { RawMarker }, t: number): (RawMarker?, RawMarker, number)
	local first, last = markers[1], markers[#markers]
	if t <= first.Time then return nil, first, 0 end
	if t >= last.Time then return markers[#markers - 1], last, 1 end
	for i = 1, #markers - 1 do
		local m0, m1 = markers[i], markers[i + 1]
		if t >= m0.Time and t <= m1.Time then
			local span = m1.Time - m0.Time
			return m0, m1, if span > 0 then (t - m0.Time) / span else 0
		end
	end
	return nil, last, 1
end

function Player:_offsetAt(t: number): CFrame
	local m0, m1, alpha = findSpan(self.Markers, t)

	-- CFrame:Lerp uses quaternion slerp for rotation — no gimbal lock,
	-- always takes the shortest path, accurate at any angle.
	local target: CFrame
	if m0 then
		target = m0.Offset:Lerp(m1.Offset, alpha)
	else
		target = CFrame.new():Lerp(m1.Offset, alpha)
	end

	-- Position
	local pos = target.Position * (self.Settings.Power or 1)
	if self.Settings.LockY then pos = Vector3.new(pos.X, 0, pos.Z) end
	local yOffset = self.Settings.YOffset
	if yOffset and yOffset ~= 0 then pos = pos + Vector3.new(0, yOffset, 0) end

	-- Rotation: pick mode
	local rotMode: RotationMode = self.Settings.RotationMode or "PerFrame"
	if self.Settings.UseRotation == false then rotMode = "None" end

	local rot: CFrame = CFrame.new()
	if rotMode == "PerFrame" then
		rot = target - target.Position
	elseif rotMode == "Smooth" then
		-- Only the NET orientation drift, distributed linearly over duration.
		-- Avoids double-rotation: high-freq body twists stay in bones,
		-- low-freq logical character rotation goes to HRP.
		local lastMarker = self.Markers[#self.Markers]
		local duration = lastMarker and lastMarker.Time or 0
		if duration > 0 then
			local netRot = (lastMarker.Offset - lastMarker.Offset.Position)
			local progress = math.clamp(t / duration, 0, 1)
			rot = CFrame.new():Lerp(netRot, progress)
		end
	else
		-- "None": no HRP rotation
		rot = CFrame.new()
	end

	local scale = self.Settings.RotationScale
	if scale ~= nil and scale ~= 1 then rot = CFrame.new():Lerp(rot, scale) end

	local scale=self.Rig.Model and self.Rig.Model:GetScale()or 1
	return Sampling.RootOffset(self.Settings.MotionData,CFrame.new(pos)*rot,scale)
end

function Player:_startBoneDriveLoop()
    local data={};local duration=0
    if self.Settings.MotionData then
        duration=self.Settings.MotionData.duration or 0
        for name,keys in self.Settings.MotionData.bones or {} do
            if self.Settings.MotionData.joint_mask[name]~=true then continue end
            data[name]={}
            for _,key in keys do table.insert(data[name],{time=key.time,cframe=CFrame.new(table.unpack(key.cframe))}) end
        end
    else data=loadAllBonePoses(self.Animation.AnimationId) end
    assert(next(data),'BoneDrive needs accessible pose data; include MotionData in the export')
    local root=self.Settings.RootBone
    -- The prepared MotionData already separates root and pose movement.
    if not self.Settings.MotionData and root==nil then root='mixamorig:Hips' end
    for name,keys in data do
        if root and root~=''and name==root and not self.Settings.MotionData then
            local copy={};for _,key in keys do table.insert(copy,{time=key.time,cframe=key.cframe.Rotation}) end;data[name]=copy
        end
        for _,key in keys do duration=math.max(duration,key.time) end
    end
    local remove=BoneLayers.Add(self,data,duration,function()
        if self.IsPlaying then self:Stop(0) end
    end)
    self._layerRemove=remove
    table.insert(self._cleanups,remove)
end

function Player:_startMotionLoop()
	if #self.Markers == 0 then return end
	local rig = self.Rig
	local settings = self.Settings
    assert(not RootOwners[rig.Adornee]or RootOwners[rig.Adornee]==self,"Only one layer may control root motion")
    RootOwners[rig.Adornee]=self

	local baselineCF = rig:GetRoot()
	local lastTime = 0
	local manualElapsed = 0 -- used when track doesn't progress (e.g. BoneDrive mode)

	local prevAnchored: boolean? = nil
	if settings.AnchorRoot then prevAnchored = rig:SetAnchored(true) end

	local prevWalkSpeed: number? = nil
	if settings.DisableMovement and rig.Humanoid then
		prevWalkSpeed = rig.Humanoid.WalkSpeed
		rig.Humanoid.WalkSpeed = 0
	end

	-- Get duration for fallback timing
	local duration = 0
	for _, m in ipairs(self.Markers) do
		if m.Time > duration then duration = m.Time end
	end

	local conn: RBXScriptConnection? = nil
	local function cleanup()
		if conn then
			conn:Disconnect()
			conn = nil
		end
		if RootOwners[rig.Adornee]==self then RootOwners[rig.Adornee]=nil end
        if prevAnchored ~= nil then rig:SetAnchored(prevAnchored);prevAnchored=nil end
		if prevWalkSpeed ~= nil and rig.Humanoid then rig.Humanoid.WalkSpeed = prevWalkSpeed;prevWalkSpeed=nil end
	end

	table.insert(self._cleanups,cleanup)
	conn = getStepSignal(settings.UpdateStep):Connect(function(dt,stepDelta)
		dt=stepDelta or dt -- Stepped also supplies absolute elapsed time first.
		if self._stopFlag or not self.IsPlaying then
			cleanup()
			return
		end
		if not rig.Adornee:IsDescendantOf(game) then
			cleanup()
			return
		end

		-- Use track.TimePosition if it's progressing; fallback to manual counter
		-- (BoneDrive mode doesn't play the track, so TimePosition stays at 0).
		local trackT = self.Track.TimePosition
        if self:_resolveMode()=="Both" then trackT=self._boneElapsed or 0 end
		local t
		if trackT > 0 or self.Track.IsPlaying or self:_resolveMode()=="Both" then
			t = trackT
		else
			manualElapsed += dt * self._speed
			t = manualElapsed
		end

		if duration > 0 and t > duration then
			t = duration -- clamp
		end

		if t + 0.05 < lastTime then baselineCF = baselineCF * self:_offsetAt(duration) end
		lastTime = t

		rig:Move(baselineCF * self:_offsetAt(t))
	end)
	table.insert(self._connections, conn)
end

function Player:Play(speed: number?, yield: boolean?)
	if self.IsPlaying then
		if speed then self:AdjustSpeed(speed) end
		return
	end

	self.IsPlaying = true
	self._stopFlag = false
    self._boneElapsed=0;self:AdjustSpeed(speed or 1)
	local mode = self:_resolveMode()

    local ok,err=pcall(function()
	-- For BoneDrive, don't even play the animator track — we're driving bones
	-- ourselves and animator might fight us by zeroing Bone.Transform each frame.
	if mode ~= "BoneDrive" and mode ~= "Both" then
		self.Track:Play(self.Settings.FadeIn or 0.1)
		if speed then self:AdjustSpeed(speed) end
	end

	if mode == "RootMotion" then
		self:_startMotionLoop()
	elseif mode == "BoneDrive" or mode == "Both" then
		self:_startBoneDriveLoop()
        if mode=="Both" then self:_startMotionLoop() end
		-- Don't auto-start HRP motion. Caller decides where to run HRP motion
		-- (typically server-side) vs BoneDrive (must be client-side because
		-- Bone.Transform changes don't replicate from server to clients).
	end

	if mode ~= "BoneDrive" and mode ~= "Both" then
		local stoppedConn: RBXScriptConnection? = nil
		stoppedConn = self.Track.Stopped:Connect(function()
            if self.IsPlaying then self:Stop(0) end
		end)
		table.insert(self._connections, stoppedConn)
	end

    end)
    if not ok then self:Stop(0);error(err) end

	if yield then self.Finished:Wait() end
end

function Player:Stop(fadeOut: number?)
    if not self.IsPlaying then return end
    self._stopFlag=true;self.IsPlaying=false
    for _,cleanup in self._cleanups do cleanup(fadeOut or self.Settings.FadeOut or .1) end;table.clear(self._cleanups)
    for _,connection in self._connections do connection:Disconnect() end;table.clear(self._connections)
    self.Track:Stop(fadeOut or self.Settings.FadeOut or .1)
    self._finished:Fire()
end
function Player:Pause()
    self._resumeSpeed=self._speed;self:AdjustSpeed(0)
end
function Player:Resume() self:AdjustSpeed(self._resumeSpeed or 1) end
function Player:AdjustSpeed(speed: number)
    assert(speed>=0,'Speed must be non-negative');self._speed=speed;self.Track:AdjustSpeed(speed)
end

function Player:Destroy()
	self:Stop(0)
    if self._layerRemove then self._layerRemove(0);self._layerRemove=nil end
    for _,cleanup in self._cleanups do cleanup() end;table.clear(self._cleanups)
	for _, c in ipairs(self._connections) do
		if c and typeof(c) == "RBXScriptConnection" then c:Disconnect() end
	end
	self._connections = {}
	self.Track:Destroy()
	self._finished:Destroy()
end

return Player
