--!strict
-- ============================================================================
-- SmartMotion / RigAdapter
-- Uniform handle for R15, R6, Mixamo (with/without Humanoid),
-- custom Models with PrimaryPart, or skinned-mesh rigs.
-- ============================================================================

local RigAdapter = {}

export type Handle = {
	Adornee: Instance,
	Model: Model?,
	Humanoid: Humanoid?,
	Animator: Animator,
	RootPart: BasePart?,
	HasRootPart: boolean,

	Move: (self: Handle, cf: CFrame) -> (),
	GetRoot: (self: Handle) -> CFrame,
	SetAnchored: (self: Handle, anchored: boolean) -> boolean?,
}

local function ensureAnimator(adornee: Instance, humanoid: Humanoid?): Animator
	if humanoid then
		local existing = humanoid:FindFirstChildOfClass("Animator")
		if existing then return existing end
		local a = Instance.new("Animator")
		a.Parent = humanoid
		return a
	end

	local controller = adornee:FindFirstChildWhichIsA("AnimationController", true)
	if not controller then
		controller = Instance.new("AnimationController")
		controller.Parent = adornee
	end
	local a = controller:FindFirstChildOfClass("Animator")
	if not a then
		a = Instance.new("Animator")
		a.Parent = controller
	end
	return a
end

local function resolveRootPart(adornee: Instance, humanoid: Humanoid?): BasePart?
	if humanoid and humanoid.RootPart then return humanoid.RootPart end

	if adornee:IsA("Model") then
		if adornee.PrimaryPart then return adornee.PrimaryPart end
		local named = adornee:FindFirstChild("HumanoidRootPart")
			or adornee:FindFirstChild("Root")
			or adornee:FindFirstChild("Hips")
			or adornee:FindFirstChild("mixamorig:Hips")
		if named and named:IsA("BasePart") then return named end
		for _, d in ipairs(adornee:GetDescendants()) do
			if d:IsA("BasePart") then return d end
		end
	end

	if adornee:IsA("BasePart") then return adornee end
	return nil
end

function RigAdapter.fromAdornee(adornee: Instance): Handle
	assert(adornee, "SmartMotion/RigAdapter: adornee is required")

	local model = if adornee:IsA("Model") then adornee else nil
	local humanoid = adornee:FindFirstChildOfClass("Humanoid")
	local animator = ensureAnimator(adornee, humanoid)
	local rootPart = resolveRootPart(adornee, humanoid)

	local handle = {
		Adornee = adornee,
		Model = model,
		Humanoid = humanoid,
		Animator = animator,
		RootPart = rootPart,
		HasRootPart = rootPart ~= nil,
	} :: Handle

	function handle:Move(cf: CFrame)
		if self.RootPart then
			self.RootPart.CFrame = cf
		elseif self.Model then
			self.Model:PivotTo(cf)
		end
	end

	function handle:GetRoot(): CFrame
		if self.RootPart then return self.RootPart.CFrame end
		if self.Model then return self.Model:GetPivot() end
		return CFrame.new()
	end

	function handle:SetAnchored(anchored: boolean): boolean?
		if not self.RootPart then return nil end
		local prev = self.RootPart.Anchored
		self.RootPart.Anchored = anchored
		return prev
	end

	return handle
end

return RigAdapter
