# SmartMotion — how to use it in a real game

🌐 **English** · [Русский](TUTORIAL.ru.md)

A step-by-step tutorial: get SmartMotion running in a real game with the
**server + client + RemoteEvent** pattern — exactly how it already works in the test
place. By the end, the NPC animates visually just like the Animation Editor preview
**and** physically moves through the world.

The ready-made scripts from this tutorial live in [../examples/](../examples/).

---

## 0. How it works (in three lines)

1. **The server** moves the `HumanoidRootPart` (root motion). `CFrame` replicates
   server→client, so everyone sees the position.
2. **The client** drives the bones (`Bone.Transform`). This does **not** replicate from
   the server — so every client must animate the bones locally.
3. **A RemoteEvent** is the bridge: the client presses a key → tells the server; the
   server starts HRP motion → commands all clients to start BoneDrive.

```
        CLIENT (pressed E)                          SERVER
              │   RemoteEvent:FireServer("full")      │
              ├──────────────────────────────────────>│
              │                                       ▼
              │                          SmartMotion RootMotion
              │                          (moves HRP, AnchorRoot)
              │   FireAllClients("start","full")      │
              │<──────────────────────────────────────┤
              ▼                                       │
   SmartMotion BoneDrive                              │  HRP.CFrame
   (RootBone="mixamorig:Hips")                        │  replicates
              │  drives all bones; for Hips only       │  to all clients
              │  rotation (translation done by HRP)    ▼
              ▼
        NPC looks like the Animation Editor AND moves through the world
```

> **Why split instead of "everything on the server"?** `Bone.Transform` doesn't
> replicate. If you run BoneDrive on the server, clients see a T-pose. `HRP.CFrame`,
> on the other hand, replicates perfectly. Hence the split: **translation → server,
> bones → client.** More detail and the math — in [REFERENCE.md](./REFERENCE.md#deep-math).

---

## 1. Install via Wally

SmartMotion is a Wally package, `realm = "shared"`, with no dependencies.

### 1.1 Add it to your project's `wally.toml`

```toml
[dependencies]
SmartMotion = "alqw/smartmotion@0.1.0"
```

### 1.2 Install

```sh
wally install
```

`Packages/SmartMotion` appears (a link to the real code in `Packages/_Index/`).

### 1.3 Mount `Packages` in Rojo

In `default.project.json` (if you haven't already):

```jsonc
"ReplicatedStorage": {
  "Packages": { "$path": "Packages" }
}
```

Now in Studio the package lives at `ReplicatedStorage.Packages.SmartMotion`.

### 1.4 (Optional) types for luau-lsp

```sh
rojo sourcemap default.project.json -o sourcemap.json
wally-package-types --sourcemap sourcemap.json Packages/
```

### 1.5 Require it in code

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
```

> No Wally / no Rojo? You can just drop the `src` folder in as a ModuleScript named
> `SmartMotion` in `ReplicatedStorage` (`init.luau` → the ModuleScript itself, the rest
> are its children). Everything after that is identical.

---

## 2. What you need in the game

| Needed | Where | Why |
|---|---|---|
| `SmartMotion` (module) | `ReplicatedStorage.Packages` | shared API for server and client |
| `SmartMotionToggle` (RemoteEvent) | `ReplicatedStorage` | client↔server bridge |
| NPC model | `Workspace` | who you're animating (skinned-mesh rig) |
| AnimationId with SM markers | — | for root motion (how to bake — [WORKFLOW.md](./WORKFLOW.md)) |

---

## 3. Step 1 — create the RemoteEvent

Either option works.

### Option A (recommended): at runtime on the server

Portable, doesn't depend on your project-file structure. At the top of the server script:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local toggle = ReplicatedStorage:FindFirstChild("SmartMotionToggle")
if not toggle then
    toggle = Instance.new("RemoteEvent")
    toggle.Name = "SmartMotionToggle"
    toggle.Parent = ReplicatedStorage
end
```

The client grabs it via `:WaitForChild("SmartMotionToggle")`.

### Option B: declaratively in Rojo

```jsonc
"ReplicatedStorage": {
  "SmartMotionToggle": { "$className": "RemoteEvent" },
  "Packages": { "$path": "Packages" }
}
```

---

## 4. Step 2 — the server script

`ServerScriptService` → `Script`. Full version:
[examples/server/SmartMotionRunner.server.luau](../examples/server/SmartMotionRunner.server.luau).
A breakdown of the key pieces:

### 4.1 Config + preload + warmup

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
local NPC_NAME = "observer"                      -- ⚙️ your NPC model's name
local animId = "rbxassetid://124447995685765"    -- ⚙️ your animation id

local RemoteEvent = ReplicatedStorage:WaitForChild("SmartMotionToggle")
local npc = Workspace:WaitForChild(NPC_NAME)

SmartMotion.preload(animId)  -- warm the marker + pose-data caches

-- invisible warmup: loads the animator track without moving the HRP
do
    local warmup = SmartMotion.new(npc, animId, { Mode = "InPlace" })
    warmup:Play(); task.wait(0.05); warmup:Destroy()
end
```

`preload` + warmup remove the "jitter" on the very first `Play` (Roblox loads the
asset, does skinning init, etc. for the first time). More — [REFERENCE.md#warmup-pattern](./REFERENCE.md#warmup-pattern).

### 4.2 Starting root motion (mode `full`)

```lua
RemoteEvent:FireAllClients("start", "full")  -- tell clients to start BoneDrive

currentMotion = SmartMotion.new(npc, animId, {
    Mode = "RootMotion",      -- move the HRP along the baked markers
    RotationMode = "None",    -- don't rotate the HRP — bones draw the turns (else double-spin)
    LockY = false,            -- true = pin to the floor (walk/run); false = allow Y (jump/climb)
    AnchorRoot = true,        -- REQUIRED for NPCs: anchored CFrame replicates without ownership conflicts
    DisableMovement = true,   -- Humanoid.WalkSpeed = 0 for the duration of the animation
})
currentMotion:Play()
currentMotion.Finished:Connect(function() stop() end)
```

The key settings and why — [REFERENCE.md#settings](./REFERENCE.md#settings).

### 4.3 Receiving the signal from the client (toggle)

```lua
RemoteEvent.OnServerEvent:Connect(function(player, mode)
    if currentMode then
        stop()                  -- already playing → second press = stop
    else
        start(mode or "full")
    end
end)
```

> This is an example without permission checks. In a real game, validate `player`/`mode`
> on the server (anti-cheat): who is allowed to trigger what.

---

## 5. Step 3 — the client LocalScript

`StarterPlayer.StarterPlayerScripts` → `LocalScript`. Full version:
[examples/client/SmartMotionController.client.luau](../examples/client/SmartMotionController.client.luau).

### 5.1 Config + hidden warmup

```lua
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
local NPC_NAME = "observer"                      -- ⚙️ same values as on the server
local animId = "rbxassetid://124447995685765"

local RemoteEvent = ReplicatedStorage:WaitForChild("SmartMotionToggle")
local npc = Workspace:WaitForChild(NPC_NAME)

SmartMotion.preload(animId)

task.spawn(function()
    repeat task.wait() until npc:FindFirstChild("HumanoidRootPart")
    local hrp = npc.HumanoidRootPart
    hrp.LocalTransparencyModifier = 1            -- hide only on your screen (doesn't replicate)
    local warmup = SmartMotion.new(npc, animId, { Mode = "BoneDrive", RootBone = "" })
    warmup:Play(); task.wait(0.1); warmup:Destroy()
    hrp.LocalTransparencyModifier = 0            -- restore visibility
end)
```

### 5.2 Input → server

```lua
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.E then
        RemoteEvent:FireServer("full")     -- bones + HRP moves
    elseif input.KeyCode == Enum.KeyCode.Q then
        RemoteEvent:FireServer("inplace")  -- bones only, HRP stays put
    end
end)
```

### 5.3 Server command → start BoneDrive locally

```lua
RemoteEvent.OnClientEvent:Connect(function(action, mode)
    if action == "start" then
        if boneMotion then boneMotion:Destroy() end
        boneMotion = SmartMotion.new(npc, animId, {
            Mode = "BoneDrive",
            RootBone = "mixamorig:Hips",  -- CRITICAL: Hips translation is done by the HRP (server),
                                          -- here we apply only Hips rotation → no double-counting
        })
        boneMotion:Play()
    elseif action == "stop" then
        if boneMotion then boneMotion:Destroy(); boneMotion = nil end
    end
end)
```

> `RootBone = "mixamorig:Hips"` is the most common source of bugs if you forget it.
> Without it, when the server already moves the HRP, the Hips bone also adds translation
> → the character drifts twice as far. For Mixamo always use `"mixamorig:Hips"` in full mode.

---

## 6. Step 4 — wire it to a real trigger

The E/Q keys are for the demo. In a game you usually use a `ProximityPrompt` / click / zone:

```lua
-- LocalScript: opened a chest / walked up to an NPC
prompt.Triggered:Connect(function()
    RemoteEvent:FireServer("full")
end)
```

The server handles `OnServerEvent` the same way — the start/stop logic doesn't change.
Multiple NPCs and different animations — the pattern is in
[REFERENCE.md#multiple-npcs-and-animations](./REFERENCE.md#multiple-npcs-and-animations).

---

## 7. NPC vs player character

| | NPC (server-owned) | Player character |
|---|---|---|
| Who moves the HRP | **The server** | The owning client (or the server) |
| `AnchorRoot` | **`true`** (else CFrame won't override physics ownership) | usually `false` (the player owns their HRP) |
| BoneDrive | On **every** client (`FireAllClients`) | At least on the owner; for others — `FireAllClients` |

For **your own** character you can drive both the HRP and the bones entirely on the
owning client (no RemoteEvent), but for honest replication to other players you still
need a server-driven HRP + BoneDrive on everyone — i.e. the same scheme.

---

## 8. "It works" checklist

- [ ] `wally install` → `ReplicatedStorage.Packages.SmartMotion` exists
- [ ] `SmartMotionToggle` (RemoteEvent) in `ReplicatedStorage`
- [ ] NPC named `NPC_NAME` in `Workspace`
- [ ] `animId` identical on server and client, markers baked (for root motion)
- [ ] Server: `RootMotion` + `AnchorRoot=true` + `RotationMode="None"`
- [ ] Client: `BoneDrive` + `RootBone="mixamorig:Hips"` (for full)
- [ ] Warmup present on both server and client
- [ ] F5 → `warmup complete` in Output → press the trigger → visuals exact on the first try

If something's off → [REFERENCE.md#troubleshooting](./REFERENCE.md#troubleshooting)
(T-pose, double-movement, "propeller", floating up on Y, etc.).
