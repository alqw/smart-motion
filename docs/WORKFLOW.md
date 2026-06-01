# SmartMotion Workflow — adding a new animation

🌐 **English** · [Русский](WORKFLOW.ru.md)

A complete step-by-step guide from getting an FBX to a working NPC in-game.

---

## Step 0. Decide the animation type

| Type | Examples | HRP motion? | Bake? |
|---|---|---|---|
| **In-place** | idle, emote, dance in place | ❌ | ❌ |
| **In-place with body twist** | flip in place, handstand, breakdance | ❌ | ❌ |
| **Direction locomotion** | walk forward, run, dash | ✅ | ✅ |
| **Dance with steps across the scene** | dance with real translation | ✅ | ✅ |
| **Vertical motion** | jump, climb, hop onto a platform | ✅ | ✅ |
| **Complex turn + move** | 180° turn + step | ✅ | ✅ |

**If it's "in-place"** — skip Step 3 (no bake needed).

---

## Step 1. Get the animation into Roblox

### Option A. Mixamo

1. Download the FBX from [mixamo.com](https://mixamo.com).
2. In Studio open the **Mixamo Animation Importer** plugin.
3. Import the FBX, pick the Target Skeleton.
4. Publish → you get `rbxassetid://YOUR_ID`.

### Option B. Animation Editor

1. Open the **Animation Editor** in Studio.
2. Select the rig.
3. Create or edit the animation.
4. **File → Publish to Roblox** → you get an AssetId.

### Option C. An existing AssetId

For in-place animations this is enough. For root motion you need a `KeyframeSequence`
in the Workspace (Step 2).

---

## Step 2. Get the KeyframeSequence into the Workspace

Only for animations that need baking.

**Command Bar** in Studio:
```lua
local seq = game:GetService("KeyframeSequenceProvider")
    :GetKeyframeSequenceAsync("rbxassetid://YOUR_ID")
seq.Parent = workspace
```

---

## Step 3 — Bake the markers (only if you need HRP motion)

### 3.1 Open the plugin

Toolbar → **SmartMotion** → **SmartMotion Baker**.

### 3.2 Select the KeyframeSequence

In the Explorer click the `KeyframeSequence`.

### 3.3 Configure the options

| Option | What | When to change |
|---|---|---|
| **Target bone** | Where to take root motion from | Leave empty (auto: `mixamorig:Hips` for Mixamo) |
| **Resample Hz** | Marker density | `0` for most. `60` for sharp/complex animations |
| **Zero first frame** | First frame = (0,0,0) | Always ✓ |
| **Close loop** | Snaps the last frame to the first | Only for **looping** animations |
| **Strip old markers** | Clears previous SM markers | Always ✓ before re-baking |

> The `LockY`, `Power`, `YOffset` options are **runtime settings**, see
> [REFERENCE](./REFERENCE.md#settings). Change them without re-baking.

### 3.4 Click Diagnose (optional)

Shows: duration, frame count, which bones have pose data.

### 3.5 Click BAKE

Output:
```
Baked 1 sequence(s):
 • dance: +202 markers [bone=mixamorig:Hips, dist=2.39 studs]
```

`dist` is the maximum HRP displacement. It should match the expected movement.

### 3.6 Publish it back

Right-click the `KeyframeSequence` → **Save to Roblox…** → new AssetId.

---

## Step 4. Hook it up in code

Replace `animId` in **two places**:

### 4.1 ServerScriptService.SmartMotionRunner

```lua
local animId = "rbxassetid://NEW_ID"
```

### 4.2 StarterPlayer.StarterPlayerScripts.LocalScript

```lua
local animId = "rbxassetid://NEW_ID"
```

---

## Step 5. Tune the runtime options by type

### Category: In-place (idle, dance in place, flip)

**Server**: don't run SmartMotion at all (or remove the `start("full")` logic).

**Client** (LocalScript):
```lua
SmartMotion.new(npc, animId, {
    Mode = "BoneDrive",
    RootBone = "",  -- drive all bones including Hips
    DisableMovement = false,
}):Play()
```

### Category: Walk / Run / Dance with steps

**Server**:
```lua
SmartMotion.new(npc, animId, {
    Mode = "RootMotion",
    RotationMode = "None",      -- bones rotate the torso, HRP only translates
    LockY = true,               -- feet on the floor
    AnchorRoot = true,          -- replicates the HRP CFrame to clients
    DisableMovement = true,
}):Play()
```

**Client**:
```lua
SmartMotion.new(npc, animId, {
    Mode = "BoneDrive",
    RootBone = "mixamorig:Hips",  -- skip Hips translation (HRP handles it)
    DisableMovement = false,
}):Play()
```

### Category: Jump / climb (needs vertical Y motion)

Same as walk/run, but **`LockY = false`** in the server settings (allow vertical motion).

### Category: Looping animation (loop forever)

When baking: ✅ **Close loop**.

At runtime:
```lua
SmartMotion.new(npc, animId, {
    -- ... the rest
    Looped = true,
}):Play()
```

---

## Step 6. Warmup (once, at init)

So the first Play doesn't "jitter" / look odd — you need an invisible warmup.

**Server** (already in `SmartMotionRunner`):
```lua
SmartMotion.preload(animId)

do
    local warmup = SmartMotion.new(npc, animId, { Mode = "InPlace" })
    warmup:Play(); task.wait(0.05); warmup:Destroy()
end
```

**Client** (already in the `LocalScript`):
```lua
SmartMotion.preload(animId)

task.spawn(function()
    repeat task.wait() until npc:FindFirstChild("HumanoidRootPart")
    local hrp = npc.HumanoidRootPart
    hrp.LocalTransparencyModifier = 1  -- hide locally
    local warmup = SmartMotion.new(npc, animId, {
        Mode = "BoneDrive", RootBone = "",
    })
    warmup:Play(); task.wait(0.1); warmup:Destroy()
    hrp.LocalTransparencyModifier = 0  -- restore
end)
```

> When you add a new animation — update the `animId` constant, the warmup picks it up.

---

## Step 7. Test it

1. F5 in Studio.
2. Wait for `warmup complete` in the Output.
3. The character appears in a T-pose.
4. Press E (or your trigger).
5. It should work exactly right immediately — no "first play weirdness".

If something's off — [Troubleshooting](./REFERENCE.md#troubleshooting).

---

## Multiple NPCs / animations

See [REFERENCE: Multiple NPCs and animations](./REFERENCE.md#multiple-npcs-and-animations).

---

## Example scenarios

### "NPC inspector: idle when you watch, dance when you approach"

```lua
local ANIMATIONS = {
    idle  = "rbxassetid://IDLE_ID",
    dance = "rbxassetid://DANCE_ID",
}

-- In SmartMotionRunner:
RemoteEvent.OnServerEvent:Connect(function(player, animKey)
    -- ... start SmartMotion with ANIMATIONS[animKey]
end)

-- From the client via a ProximityPrompt:
RemoteEvent:FireServer("dance")
```

### "Climb onto a block"

With `LockY = false` in the server settings. After Finished the character stays where
the Hips bone visually ended. If you need it exactly "on the block" — you can snap the
HRP manually after Finished:

```lua
currentMotion.Finished:Connect(function()
    local hrp = npc.HumanoidRootPart
    local target = workspace.Block01
    hrp.CFrame = CFrame.new(
        hrp.Position.X,
        target.Position.Y + target.Size.Y/2 + hrp.Size.Y/2,
        hrp.Position.Z
    ) * (hrp.CFrame - hrp.CFrame.Position)
    stop()
end)
```

---

## "New animation ready" checklist

- [ ] AssetId obtained and published
- [ ] (Root motion?) KeyframeSequence in the Workspace
- [ ] (Root motion?) Bake run, Output showed `+N markers`
- [ ] (Root motion?) Saved back to Roblox, got a new AssetId
- [ ] `animId` swapped in SmartMotionRunner
- [ ] `animId` swapped in the LocalScript
- [ ] `SmartMotion.new` options set per the table (Step 5)
- [ ] Warmup uses the same animId (if you add a parallel animation, add a second warmup)
- [ ] F5 → wait for warmup → E → works visually on the first try
```
