# SmartMotion Reference

🌐 **English** · [Русский](REFERENCE.ru.md)

Full API, options, data formats, troubleshooting, math.

---

## API

### `SmartMotion.new(adornee, animation, settings) → Player`

Creates a player instance for an animation.

**Parameters**:
- `adornee: Instance` — usually the character `Model` (with a `Humanoid` inside).
  Can also be a `BasePart` or a `Model` without a Humanoid (an `AnimationController`
  is used).
- `animation: Animation | string` — an `Animation` instance or a string
  `"rbxassetid://..."`.
- `settings: Settings?` — the options table (see below).

**Returns**: a Player object with methods `:Play()`, `:Stop()`, `:Pause()`,
`:Resume()`, `:Destroy()`, `:AdjustSpeed()`, and the `.Finished` event.

### `SmartMotion.preload(animation)`

Preloads **markers + bone pose data** into the cache. Use it at init so the first
`:Play()` doesn't lag.

```lua
SmartMotion.preload("rbxassetid://...")
```

### `SmartMotion.hasRootMotion(animation) → boolean`

Checks whether the animation has baked SM markers.

### `Player.loadMarkers(animationId)` (internal but public)

Loads markers into the cache. `SmartMotion.preload` already calls this.

### `Player.loadBoneData(animationId)` (internal but public)

Loads pose data for all bones into the cache. `SmartMotion.preload` already calls this.

### `Player.getRootBoneEndDelta(animationId, boneName?) → CFrame`

Returns the CFrame delta of the root bone between the first and last keyframe. Used
when you need to know "where the HRP should finally arrive" — e.g. to snap onto a
target after Finished.

`boneName` defaults to `"mixamorig:Hips"`.

---

## Settings

```lua
SmartMotion.new(npc, animId, {
    Mode = ...,
    RotationMode = ...,
    -- etc
})
```

### `Mode: "Auto" | "InPlace" | "RootMotion" | "BoneDrive"`

| Value | What it does |
|---|---|
| `"Auto"` | If SM markers exist → `RootMotion`. Otherwise → `InPlace`. |
| `"InPlace"` | Just plays the AnimationTrack. Relies on a working animator (not suitable for skinned mesh). |
| `"RootMotion"` | Moves the HRP along the baked markers. Doesn't touch bones. |
| `"BoneDrive"` | Doesn't play the Track. Reads pose data itself and sets `Bone.Transform` every frame. |

**Standard setup for a Mixamo skinned mesh**:
- Server-side: `RootMotion`
- Client-side: `BoneDrive` with `RootBone = "mixamorig:Hips"`

### `RotationMode: "PerFrame" | "Smooth" | "None"`

Controls how the HRP gets rotation from the markers (only in `RootMotion` mode).

| Value | When to use |
|---|---|
| `"PerFrame"` | Every frame the HRP rotates per the pose rotation. **Not recommended** for Mixamo — bones already rotate the torso, you'll get double-spin. |
| `"Smooth"` | Only the final orientation drift, spread linearly. Useful for a walk with a turn. |
| `"None"` | The HRP doesn't rotate. **Default for Mixamo** — bones draw all the turns via Hips rotation. |

### `RootBone: string?` (BoneDrive only)

The name of the bone whose **translation** is handled by HRP RootMotion (not by
BoneDrive). Only that bone's **rotation** is applied in BoneDrive.

| Value | Behavior |
|---|---|
| `nil` (default) | `"mixamorig:Hips"` |
| `"mixamorig:Hips"` | Standard for Mixamo. Skip translation, keep rotation. |
| `""` (empty) | Drive ALL bones fully (including Hips translation). Use for in-place mode when the HRP doesn't move. |
| `"Hips"` / `"Root"` / etc. | For non-Mixamo rigs. |

### `AnchorRoot: boolean`

Anchors the HRP before the motion loop, restores it after.

**Required for NPCs** (server-side) — anchored CFrame writes replicate to clients
normally, without network ownership conflicts.

For a player character: not needed (the player owns their HRP).

### `LockY: boolean`

Zeroes the vertical component of the HRP delta every frame. Use for:
- Locomotion (walk/run) where the character moves along the floor
- Dance with steps

**Don't use** for jumps or climbing with lift — you need the vertical.

### `DisableMovement: boolean`

Sets `Humanoid.WalkSpeed = 0` for the duration of the animation. Restores it after.
Useful so the default walk doesn't compete with the root motion.

### `Power: number` (default `1`)

A multiplier on the positional delta. `2` = twice as far. `0.5` = half as far.

### `YOffset: number` (default `0`)

An extra Y offset. Can be used to lift the character during the animation.

### `Looped: boolean?`

Overrides the animation's Looped flag. If nil — uses whatever is in the animation.

### `FadeIn: number` (default `0.1`)
### `FadeOut: number` (default `0.1`)

Fade times for the AnimationTrack (don't affect BoneDrive).

### `Priority: Enum.AnimationPriority?`

Priority for the AnimationTrack. Use `Action4` for the most important ones.
Doesn't affect BoneDrive.

### `UpdateStep: "Heartbeat" | "RenderStepped" | "Stepped"` (default `Heartbeat`)

Which RunService event to use for the motion loop. `Heartbeat` is the norm.
`RenderStepped` for visually critical effects (smoother, but more expensive).

### `UseRotation: boolean?` (legacy)

`false` = equivalent to `RotationMode = "None"`. Prefer `RotationMode`.

### `RotationScale: number?` (default `1`)

A multiplier on the rotation magnitude. `0.5` = half rotation. `0` = no rotation.

---

## Player object methods

### `:Play(speed: number?, yield: boolean?)`

Starts the animation.
- `speed` — speed multiplier (default 1).
- `yield` — if true, the method blocks until the animation finishes.

### `:Stop(fadeOut: number?)`

Stops it. `fadeOut` overrides `FadeOut`.

### `:Pause()` / `:Resume()`

Via `Track:AdjustSpeed(0)` / `AdjustSpeed(1)`.

### `:AdjustSpeed(speed: number)`

Changes the speed on the fly.

### `:Destroy()`

Stops, disconnects all events, frees resources.

### `.Finished: RBXScriptSignal`

Fires when the track ends (or BoneDrive reaches the end of its duration).

### `.IsPlaying: boolean`
### `.HasRootMotion: boolean`
### `.Track: AnimationTrack`
### `.Markers: { RawMarker }`
### `.Rig: RigAdapter.Handle`

State/references for direct access.

---

## Marker format

Baked markers are `Keyframe` instances named `SM;<csv>`:

| CSV length | Format | Description |
|---|---|---|
| 3 | `px,py,pz` | Position only |
| 4 | `px,py,pz, yawDeg` | Position + yaw |
| 6 | `px,py,pz, pitchDeg,yawDeg,rollDeg` | Position + Euler XYZ (legacy, gimbal lock) |
| 7 | `px,py,pz, axisX,axisY,axisZ, angleDeg` | Position + axis-angle (default) |
| 12 | `px,py,pz, m11..m33` | Position + full matrix (lossless) |

The plugin writes format 7 (axis-angle). MarkerCodec can decode all 5.

---

## Multiple NPCs and animations

```lua
-- ServerScriptService.SmartMotionRunner

local ANIMATIONS = {
    dance = "rbxassetid://...",
    walk  = "rbxassetid://...",
    jump  = "rbxassetid://...",
}

local activeMotions = {}  -- npcName → currentMotion

local function stop(npcName)
    local m = activeMotions[npcName]
    if m then m:Destroy(); activeMotions[npcName] = nil end
    RemoteEvent:FireAllClients("stop", npcName)
end

local function start(npcName, animKey)
    if activeMotions[npcName] then stop(npcName) end

    local npc = Workspace:FindFirstChild(npcName)
    local animId = ANIMATIONS[animKey]
    if not npc or not animId then return end

    local motion = SmartMotion.new(npc, animId, {
        Mode = "RootMotion",
        RotationMode = "None",
        LockY = true,
        AnchorRoot = true,
        DisableMovement = true,
    })
    activeMotions[npcName] = motion
    RemoteEvent:FireAllClients("start", npcName, animId)
    motion:Play()
    motion.Finished:Connect(function() stop(npcName) end)
end

RemoteEvent.OnServerEvent:Connect(function(player, action, npcName, animKey)
    if action == "start" then start(npcName, animKey)
    elseif action == "stop" then stop(npcName) end
end)
```

```lua
-- LocalScript

local activeBoneMotions = {}

RemoteEvent.OnClientEvent:Connect(function(action, npcName, animId)
    local npc = Workspace:FindFirstChild(npcName)
    if not npc then return end

    if action == "start" then
        if activeBoneMotions[npcName] then activeBoneMotions[npcName]:Destroy() end
        activeBoneMotions[npcName] = SmartMotion.new(npc, animId, {
            Mode = "BoneDrive",
            RootBone = "mixamorig:Hips",
        })
        activeBoneMotions[npcName]:Play()
    elseif action == "stop" then
        local m = activeBoneMotions[npcName]
        if m then m:Destroy(); activeBoneMotions[npcName] = nil end
    end
end)

-- Triggers:
SomePrompt.Triggered:Connect(function()
    RemoteEvent:FireServer("start", "observer", "dance")
end)
```

---

## Warmup pattern

On the first Play on a rig the Roblox engine does a lot "for the first time":
- `animator:LoadAnimation(anim)` loads the asset
- Bone instance lookups (54 `FindFirstChild` calls for a skinned mesh)
- Skinned-mesh skinning state init
- Heartbeat callback overhead on new connections
- physics state on anchoring

Together these overheads add up to milliseconds — noticeable as "weirdness" / jitter
on the first Play.

**Solution**: an invisible warmup at init.

### Server warmup (invisible)

```lua
SmartMotion.preload(animId)

do
    -- InPlace mode doesn't move the HRP visually, but loads the animator track into cache
    local warmup = SmartMotion.new(npc, animId, { Mode = "InPlace" })
    warmup:Play()
    task.wait(0.05)
    warmup:Destroy()
end
```

### Client warmup (hidden locally)

```lua
SmartMotion.preload(animId)

task.spawn(function()
    repeat task.wait() until npc:FindFirstChild("HumanoidRootPart")
    local hrp = npc.HumanoidRootPart
    hrp.LocalTransparencyModifier = 1  -- hide only locally, doesn't replicate

    local warmup = SmartMotion.new(npc, animId, {
        Mode = "BoneDrive", RootBone = "",
    })
    warmup:Play()
    task.wait(0.1)  -- ~6 frames of warmup
    warmup:Destroy()

    hrp.LocalTransparencyModifier = 0  -- restore visibility
end)
```

After the warmup the character is visible in a T-pose. The first user-triggered Play
uses already-hot caches.

---

## Troubleshooting

### The character stands still, doesn't move

**Check**:
- Is server-side SmartMotion starting? Is `[Server] FULL mode...` in the Output?
- Is `AnchorRoot = true` in the settings? Without it the server can't override client physics.
- Is `Mode = "RootMotion"` or `"Auto"` (not `"InPlace"`)?
- Does the animation have SM markers? Run **Diagnose** in the plugin.

### The character moves but is in a T-pose

The client didn't start BoneDrive.

**Check**:
- Is it a **LocalScript** in `StarterPlayerScripts`, not a Script?
- Did the RemoteEvent fire `"start"` from the server?
- Is `Mode = "BoneDrive"` in the client settings?

### The body visually moves twice as far as it should (DOUBLE)

`RootBone` isn't set in BoneDrive, while the server is also doing RootMotion.

**Fix**: in the client settings set `RootBone = "mixamorig:Hips"` for full mode.
This skips the Hips translation in BoneDrive — HRP RootMotion handles it.

### The body doesn't do 180/360 turns in a dance

`RootBone = ""` for in-place mode → drive all bones. If the body doesn't rotate in
full mode — check that `RootBone = "mixamorig:Hips"` (not `""` and not nil).
SmartMotion applies rotation for the root bone itself; translation is skipped.

### The first Play is "weird" / jittery, later ones are exact

The warmup wasn't done or didn't work.

**Check**:
- Is there warmup code after `SmartMotion.preload(animId)` on **both** server and client?
- Server warmup — `Mode = "InPlace"` (not RootMotion, so the HRP doesn't move)
- Client warmup — `LocalTransparencyModifier = 1` before the warmup, restore after

### The character floats upward with each animation

The Y component of the HRP delta accumulates.

**Fix**: `LockY = true` in the **server** settings. Zeroes Y on the fly.

### The character spins like a "propeller" / randomly

The HRP gets rotation that the bones already handle.

**Fix**: `RotationMode = "None"` in the **server** settings. Bones do all the turns,
the HRP doesn't duplicate them.

### Feet in the air while walking

The Hips bone bobbing is applied to the HRP → the HRP bounces → feet in the air.

**Fix**: `LockY = true`.

### A jump doesn't lift the character

`LockY = true` blocks vertical motion.

**Fix**: for jumps use `LockY = false`.

### The animation drifts with each loop

The net displacement between the first and last frame is non-zero.

**Fix**: enable ✅ **Close loop** when baking.

### Different players see different animations

BoneDrive must run on every client.

**Check**:
- BoneDrive in a LocalScript (`StarterPlayer.StarterPlayerScripts`)
- `RemoteEvent:FireAllClients()` (not `FireClient` for a single player)

### Bone not found (`bone: nil` in the plugin Output)

**Check**:
- Is the bone name correct? Mixamo usually has the `mixamorig:` prefix.
- Use **Diagnose** in the plugin — it shows which bones exist.
- Leave the **Target bone** field empty — auto-detect.

### Climb / jump: collision isn't on the block

The bone does the Y motion, the HRP follows it per the bake — but the exact height
depends on how well the pose's Y matches the block height.

**Options**:
- Tweak `Power` (e.g. `0.8`) to get closer
- Snap the HRP to the desired position manually in Finished
- Use `Player.getRootBoneEndDelta(animId)` to know where the HRP will arrive

---

## Known limitations

1. **The Animator doesn't work on skinned-mesh Mixamo rigs** in the current Roblox
   version. BoneDrive solves it.

2. **Bone.Transform doesn't replicate**. BoneDrive must be in a LocalScript.

3. **Roblox's `Bone.WorldCFrame` doesn't reflect the Transform cascade** —
   `Spine.WorldCFrame` shows the rest pose even when `Hips.Transform` is rotated.
   It works **visually** (skinning renders correctly), but if you read
   `Bone.WorldCFrame` for other logic — you get stale values.

4. **`Slerp` interpolation in `CFrame:Lerp`** always takes the shortest path. For
   animations with rotation > 180° between two adjacent markers, interpolation goes
   the wrong way. **Fix**: increase **Resample Hz** in the plugin (60–120).

5. **The bake ignores bone hierarchy** — only single-bone pose data. For deriving a
   composite rotation (across several bones in a chain) the bake is an approximation.

6. **Collision in T-pose**: the HRP MeshPart collision is based on the rest pose and
   isn't updated during animation. The capsule always has the same T-pose shape.

---

## Deep math

### Why "HRP translation + BoneDrive skipping Hips translation" is correct

In the Animation Editor preview, with the HRP at world identity:
```
Hips world = HRP * Hips_rest * pose_full
           = identity * Hips_rest * pose_full
           = Hips_rest * pose_full
```

At runtime with Option A:
```
Hips world = HRP_moved * Hips_rest * pose_rotation_only
           = (identity * pose_translation) * Hips_rest * pose_rotation_only
           = pose_translation * Hips_rest * pose_rotation_only

If we decompose pose_full = pose_translation * pose_rotation:
Anim Editor Hips world = Hips_rest * pose_translation * pose_rotation
Runtime A Hips world   = pose_translation * Hips_rest * pose_rotation_only
```

For simplicity assume `Hips_rest` commutes with `pose_translation` (mostly true — a
translation matrix * rotation matrix is order-independent for a pure translation).
Then they're equal.

In practice, for a Mixamo skin this works perfectly.

### Bone-level composition in BoneDrive

```lua
function applyAt(t)
    for name, bone in pairs(boneInstances) do
        bone.Transform = interpolatePose(boneData[name], t)
    end
    if rootBoneInst and boneData[rootBoneName] then
        local pose = interpolatePose(boneData[rootBoneName], t)
        rootBoneInst.Transform = pose - pose.Position  -- rotation only
    end
end
```

`pose - pose.Position` is a CFrame trick: subtracts the translation, keeps the
rotation. The result = a pure rotation CFrame.

### HRP motion loop

```lua
function _startMotionLoop()
    local baselineCF = rig:GetRoot()
    local elapsed = 0

    conn = Heartbeat:Connect(function(dt)
        local trackT = self.Track.TimePosition
        local t = trackT > 0 and trackT or (elapsed += dt; elapsed)

        -- Detect loop wrap, accumulate baseline so loops continue
        if t + 0.05 < lastTime then
            baselineCF = baselineCF * offsetAt(lastTime)
        end
        lastTime = t

        rig:Move(baselineCF * offsetAt(t))
    end)
end
```

`baselineCF * offsetAt(t)` composes the delta on top of the starting pose. On
repeating loops the baseline accumulates so the animation continues from where it
ended (for walk-like animations).
```
