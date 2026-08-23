--!nocheck
-- ============================================================================
-- SmartMotion Baker — bakes HRP root motion markers into a KeyframeSequence.
-- Runtime tweaks (LockY, Power, RootBone, etc) live in SmartMotion settings,
-- not here. This plugin only writes marker data into the sequence.
--
-- To install from the repo root, run:
--   lune run install-plugin
-- See INSTALL.md for details and manual fallback steps.
-- ============================================================================

local Selection = game:GetService("Selection")
local TweenService = game:GetService("TweenService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local PREFIX = "SM;"
local DEFAULT_PLUGIN_ICON = "rbxasset://textures/StudioSharedUI/scripts.png"

local AUTO_CANDIDATES = {
	"mixamorig:Hips", "Hips", "Root",
	"LowerTorso", "Torso", "UpperTorso",
	"HumanoidRootPart",
}

local function encodeAxisAngle(cf)
	local p = cf.Position
	local axis, angle = (cf - p):ToAxisAngle()
	if axis.Magnitude < 1e-6 then axis = Vector3.new(0, 1, 0) end
	return string.format("%s%.4f,%.4f,%.4f,%.5f,%.5f,%.5f,%.4f",
		PREFIX, p.X, p.Y, p.Z, axis.X, axis.Y, axis.Z, math.deg(angle))
end

local function isMarker(name) return string.sub(name, 1, #PREFIX) == PREFIX end

local function stripMarkers(seq)
	local n = 0
	for _, kf in ipairs(seq:GetKeyframes()) do
		if isMarker(kf.Name) then kf:Destroy(); n += 1 end
	end
	return n
end

local function findPose(parent, name)
	for _, child in ipairs(parent:GetChildren()) do
		if child:IsA("Pose") then
			if child.Name == name then return child end
			local nested = findPose(child, name)
			if nested then return nested end
		end
	end
	return nil
end

local function findRootPose(kf, preferred)
	if preferred and preferred ~= "" then
		local p = findPose(kf, preferred)
		if p then return p, preferred end
	end
	for _, name in ipairs(AUTO_CANDIDATES) do
		local p = findPose(kf, name)
		if p then return p, name end
	end
	return nil, nil
end

local function sortedKeyframes(seq)
	local list = {}
	for _, kf in ipairs(seq:GetKeyframes()) do
		if not isMarker(kf.Name) then table.insert(list, kf) end
	end
	table.sort(list, function(a, b) return a.Time < b.Time end)
	return list
end

local POSE_STYLE_MAP = {
	[Enum.PoseEasingStyle.Linear]  = Enum.EasingStyle.Linear,
	[Enum.PoseEasingStyle.Cubic]   = Enum.EasingStyle.Cubic,
	[Enum.PoseEasingStyle.Bounce]  = Enum.EasingStyle.Bounce,
	[Enum.PoseEasingStyle.Elastic] = Enum.EasingStyle.Elastic,
}
local POSE_DIR_MAP = {
	[Enum.PoseEasingDirection.In]    = Enum.EasingDirection.In,
	[Enum.PoseEasingDirection.Out]   = Enum.EasingDirection.Out,
	[Enum.PoseEasingDirection.InOut] = Enum.EasingDirection.InOut,
}
local function evalEasing(alpha, ps, pd)
	if ps == Enum.PoseEasingStyle.Constant then return alpha >= 1 and 1 or 0 end
	return TweenService:GetValue(alpha,
		POSE_STYLE_MAP[ps] or Enum.EasingStyle.Linear,
		POSE_DIR_MAP[pd] or Enum.EasingDirection.InOut)
end

local Baker = {}

function Baker.diagnose(seq)
	local out = { "=== SEQUENCE ===", "Name: " .. seq:GetFullName() }
	local frames = sortedKeyframes(seq)
	table.insert(out, "Keyframes (non-marker): " .. #frames)
	local maxT = 0
	for _, kf in ipairs(frames) do if kf.Time > maxT then maxT = kf.Time end end
	table.insert(out, string.format("Duration: %.3f sec", maxT))
	table.insert(out, "Bones with poses:")
	for _, name in ipairs(AUTO_CANDIDATES) do
		local count = 0
		for _, kf in ipairs(frames) do
			if findPose(kf, name) then count += 1 end
		end
		if count > 0 then
			table.insert(out, string.format("  - %s: %d poses", name, count))
		end
	end
	return table.concat(out, "\n")
end

function Baker.bake(seq, opts, onStatus)
	onStatus = onStatus or function() end
	if opts.stripFirst then stripMarkers(seq) end

	local frames = sortedKeyframes(seq)
	if #frames < 2 then error("Sequence has fewer than 2 usable keyframes") end

	local zero, bone = nil, nil
	if opts.zeroFirstFrame then
		for _, kf in ipairs(frames) do
			local pose, b = findRootPose(kf, opts.rootBone)
			if pose then
				zero = { pos = pose.CFrame.Position, rot = pose.CFrame - pose.CFrame.Position }
				bone = b
				break
			end
		end
	end

	local poses = {}
	for _, kf in ipairs(frames) do
		local pose, b = findRootPose(kf, opts.rootBone)
		if pose then
			bone = bone or b
			table.insert(poses, {
				time = kf.Time,
				cframe = pose.CFrame,
				easingStyle = pose.EasingStyle,
				easingDirection = pose.EasingDirection,
			})
		end
	end
	if #poses == 0 then error("No poses found. Click Diagnose.") end

	local samples = {}

	local function process(t, cf)
		if zero then
			cf = CFrame.new(cf.Position - zero.pos) * (zero.rot:Inverse() * (cf - cf.Position))
		end
		table.insert(samples, { time = t, cframe = cf })
	end

	if opts.resample and opts.resampleRate > 0 then
		onStatus("Resampling...")
		local function interpolate(t)
			if t <= poses[1].time then return poses[1].cframe end
			if t >= poses[#poses].time then return poses[#poses].cframe end
			for i = 1, #poses - 1 do
				local p0, p1 = poses[i], poses[i + 1]
				if t >= p0.time and t <= p1.time then
					local span = p1.time - p0.time
					if span <= 0 then return p1.cframe end
					local raw = (t - p0.time) / span
					return p0.cframe:Lerp(p1.cframe,
						evalEasing(raw, p1.easingStyle, p1.easingDirection))
				end
			end
			return poses[#poses].cframe
		end
		local step = 1 / opts.resampleRate
		local startT, endT = poses[1].time, poses[#poses].time
		local t = startT
		while t <= endT + 1e-6 do
			process(t, interpolate(t))
			t = t + step
		end
	else
		for _, p in ipairs(poses) do process(p.time, p.cframe) end
	end

	if opts.closeLoop and #samples >= 2 then
		local netDrift = samples[#samples].cframe
		local duration = samples[#samples].time - samples[1].time
		if duration > 0 then
			for _, s in ipairs(samples) do
				local progress = (s.time - samples[1].time) / duration
				local correction = CFrame.new():Lerp(netDrift, progress):Inverse()
				s.cframe = s.cframe * correction
			end
		end
	end

	onStatus(string.format("Writing %d markers...", #samples))
	for _, s in ipairs(samples) do
		local new = Instance.new("Keyframe")
		new.Time = s.time
		new.Name = encodeAxisAngle(s.cframe)
		new.Parent = seq
	end

	local maxDist = 0
	for _, s in ipairs(samples) do
		local d = s.cframe.Position.Magnitude
		if d > maxDist then maxDist = d end
	end
	return #samples, bone, maxDist
end

function Baker.collect(roots)
	local out, seen = {}, {}
	local function visit(i)
		if i:IsA("KeyframeSequence") and not seen[i] then
			seen[i] = true; table.insert(out, i)
		end
	end
	for _, r in ipairs(roots) do
		visit(r)
		for _, d in ipairs(r:GetDescendants()) do visit(d) end
	end
	return out
end

-- ── UI ───────────────────────────────────────────────────────────────────

local toolbar = plugin:CreateToolbar("SmartMotion")
local btn = toolbar:CreateButton(
	"SmartMotion Baker",
	"Bake HRP root motion markers into selected KeyframeSequence",
	DEFAULT_PLUGIN_ICON
)

local widget = plugin:CreateDockWidgetPluginGui(
	"SmartMotionBaker_Widget",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 380, 480, 340, 400)
)
widget.Title = "SmartMotion Baker"
btn.Click:Connect(function() widget.Enabled = not widget.Enabled end)

local C = {
	BG = Color3.fromRGB(30,30,30), IN = Color3.fromRGB(45,45,45),
	TX = Color3.fromRGB(220,220,220), MUTED = Color3.fromRGB(140,140,140),
	BLUE = Color3.fromRGB(60,110,180), RED = Color3.fromRGB(150,80,80),
	GREEN = Color3.fromRGB(140,220,140), ORANGE = Color3.fromRGB(220,180,140),
	ERR = Color3.fromRGB(255,120,120), PURPLE = Color3.fromRGB(140,100,200),
	TEAL = Color3.fromRGB(80,160,170),
}

local function label(text, parent, order)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1; l.Size = UDim2.new(1,-16,0,18)
	l.Font = Enum.Font.SourceSans; l.TextSize = 13
	l.TextColor3 = C.MUTED; l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text; l.LayoutOrder = order; l.Parent = parent
end

local function box(default, placeholder, parent, order)
	local b = Instance.new("TextBox")
	b.Size = UDim2.new(1,-16,0,28); b.BackgroundColor3 = C.IN
	b.BorderSizePixel = 0; b.Font = Enum.Font.Code; b.TextSize = 14
	b.TextColor3 = C.TX; b.PlaceholderColor3 = C.MUTED
	b.PlaceholderText = placeholder or ""; b.Text = default or ""
	b.ClearTextOnFocus = false; b.LayoutOrder = order; b.Parent = parent
	return b
end

local function button(text, parent, order, color)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1,-16,0,32); b.BackgroundColor3 = color or C.BLUE
	b.BorderSizePixel = 0; b.Font = Enum.Font.SourceSansBold; b.TextSize = 14
	b.TextColor3 = Color3.new(1,1,1); b.AutoButtonColor = true
	b.Text = text; b.LayoutOrder = order; b.Parent = parent
	return b
end

local function checkbox(text, default, parent, order)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1; f.Size = UDim2.new(1,-16,0,24)
	f.LayoutOrder = order; f.Parent = parent
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(20,20); b.Position = UDim2.fromOffset(0,2)
	b.BackgroundColor3 = C.IN; b.BorderSizePixel = 1
	b.BorderColor3 = Color3.fromRGB(80,80,80); b.Font = Enum.Font.SourceSansBold
	b.TextSize = 16; b.TextColor3 = C.GREEN
	b.Text = default and "v" or ""; b.AutoButtonColor = true; b.Parent = f
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1; l.Position = UDim2.fromOffset(28,0)
	l.Size = UDim2.new(1,-28,1,0); l.Font = Enum.Font.SourceSans; l.TextSize = 14
	l.TextColor3 = C.TX; l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text; l.Parent = f
	local state = default and true or false
	b.MouseButton1Click:Connect(function()
		state = not state; b.Text = state and "v" or ""
	end)
	return { get = function() return state end }
end

local root = Instance.new("Frame")
root.Size = UDim2.fromScale(1,1); root.BackgroundColor3 = C.BG
root.BorderSizePixel = 0; root.Parent = widget

local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0,8); pad.PaddingLeft = UDim.new(0,8)
pad.PaddingRight = UDim.new(0,8); pad.Parent = root

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0,6); listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center; listLayout.Parent = root

label("Target bone (empty = auto):", root, 1)
local boneBox = box("", "mixamorig:Hips / Hips / LowerTorso", root, 2)

label("Resample Hz (0 = use original keyframes):", root, 3)
local rateBox = box("0", "0 / 30 / 60", root, 4)

local cbZero      = checkbox("Zero first frame", true, root, 5)
local cbCloseLoop = checkbox("Close loop (for looping anims)", false, root, 6)
local cbStrip     = checkbox("Strip old markers before bake", true, root, 7)

local bakeBtn  = button("BAKE", root, 8, C.PURPLE)
local stripBtn = button("Strip Markers Only", root, 9, C.RED)
local diagBtn  = button("Diagnose", root, 10, C.TEAL)

label("Output:", root, 11)
local output = Instance.new("TextLabel")
output.Size = UDim2.new(1,-16,0,160)
output.BackgroundColor3 = Color3.fromRGB(20,20,20); output.BorderSizePixel = 0
output.Font = Enum.Font.Code; output.TextSize = 11
output.TextColor3 = C.MUTED; output.TextXAlignment = Enum.TextXAlignment.Left
output.TextYAlignment = Enum.TextYAlignment.Top; output.TextWrapped = true
output.Text = "Select KeyframeSequence(s) in Explorer, click BAKE.\n\nLockY, Power, RootBone, etc are runtime options - set in your\ncode, not here. This plugin only writes marker data.\n\nClose loop: only for looping anims where end doesn't\nmatch start. Modifies markers to eliminate drift."
output.LayoutOrder = 12; output.Parent = root

local outPad = Instance.new("UIPadding")
outPad.PaddingTop = UDim.new(0,4); outPad.PaddingLeft = UDim.new(0,6)
outPad.PaddingRight = UDim.new(0,6); outPad.Parent = output

local function setOut(text, color)
	output.Text = text; output.TextColor3 = color or C.MUTED
end

local function readOpts()
	local rate = tonumber(rateBox.Text) or 0
	return {
		rootBone = boneBox.Text,
		resample = rate > 0, resampleRate = math.max(rate, 1),
		zeroFirstFrame = cbZero.get(),
		closeLoop = cbCloseLoop.get(),
		stripFirst = cbStrip.get(),
	}
end

bakeBtn.MouseButton1Click:Connect(function()
	local seqs = Baker.collect(Selection:Get())
	if #seqs == 0 then setOut("[!] Select a KeyframeSequence first.", C.ERR); return end
	local opts = readOpts()
	task.spawn(function()
		local recording = ChangeHistoryService:TryBeginRecording("SmartMotion Bake")
		local lines = { string.format("Baked %d sequence(s):", #seqs) }
		local err = false
		for _, seq in ipairs(seqs) do
			local ok, count, bone, dist = pcall(function()
				return Baker.bake(seq, opts, function(msg) setOut(msg, C.ORANGE) end)
			end)
			if ok then
				table.insert(lines, string.format(" - %s: +%d markers [bone=%s, dist=%.2f studs]",
					seq.Name, count, tostring(bone), dist or 0))
			else
				err = true
				table.insert(lines, " - " .. seq.Name .. " ERROR: " .. tostring(count))
			end
		end
		if recording then
			ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
		end
		setOut(table.concat(lines, "\n"), err and C.ERR or C.GREEN)
	end)
end)

stripBtn.MouseButton1Click:Connect(function()
	local seqs = Baker.collect(Selection:Get())
	if #seqs == 0 then setOut("[!] Select a KeyframeSequence first.", C.ERR); return end
	local lines = { string.format("Stripped %d sequence(s):", #seqs) }
	for _, seq in ipairs(seqs) do
		table.insert(lines, string.format(" - %s: -%d markers", seq.Name, stripMarkers(seq)))
	end
	setOut(table.concat(lines, "\n"), C.ORANGE)
end)

diagBtn.MouseButton1Click:Connect(function()
	local seqs = Baker.collect(Selection:Get())
	if #seqs == 0 then setOut("[!] Select a KeyframeSequence first.", C.ERR); return end
	setOut(Baker.diagnose(seqs[1]), C.TX)
end)
