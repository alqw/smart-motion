# SmartMotion 0.2.2 (local development)

0.2.1 preserves the original trajectory root when a body mask disables its pose, so upper-body recoil is not stripped as horizontal root drift. 0.2.0 added per-playback tracks, JointMask, LayerWeight, portable MotionData, Both mode, priority-based bone layers and isolated cleanup. The local version has not been published to Wally. Build `dist/SmartMotion.rbxmx` from this repository. See README.ru.md for delivery integration.

🌐 **English** · [Русский](README.ru.md)

Root motion + bone-driven animation system for Roblox. It solves the skinned-mesh
rig problem (Mixamo and similar), where the stock `Animator` doesn't move the bones,
and it gives you honest root motion without double-counting.

> **TL;DR**: makes animations look exactly like the Animation Editor preview
> (including flips, handstands, body twists) AND physically move the character
> through the world (like root motion in Unity / Unreal). Collision follows the body.

---

## Installation

Via [Wally](https://wally.run) — add to your project's `wally.toml`:

```toml
[dependencies]
SmartMotion = "alqw/smartmotion@0.1.0"
```

```sh
wally install
```

The package lands in `ReplicatedStorage.Packages.SmartMotion`:

```lua
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
```

The full guide for integrating into a real game (server + client + RemoteEvent) —
**[docs/TUTORIAL.md](docs/TUTORIAL.md)**.

---

## Why you need this

### Problem 1: Stock Animator + skinned mesh = the body isn't animated

When you import a Mixamo character as a skinned mesh:
- `HumanoidRootPart` = `MeshPart` (the whole body is one skinned mesh)
- A hierarchy of `Bone` instances inside the MeshPart

When you call `Animator:LoadAnimation(anim):Play()`:
- ✓ The track starts, `IsPlaying = true`
- ✗ `Bone.Transform` **stays identity** — the animator doesn't write to the bones
- ✗ `Track.TimePosition` **stays 0**
- ✗ The body doesn't visually move

**SmartMotion's workaround**: `BoneDrive` mode reads the pose data from the
`KeyframeSequence` itself and sets `Bone.Transform` manually every frame.

### Problem 2: Roblox has no root motion out of the box

Roblox animations are "in-place" — they move bones relative to the HRP, but the HRP
itself doesn't move. To physically move the character you need a separate mechanism.

**SmartMotion's workaround**: `RootMotion` mode bakes the positional offsets of
`mixamorig:Hips` into markers (`Keyframe`s named `SM;x,y,z,...`), and the runtime
sets `HRP.CFrame` each frame according to the interpolated marker.

### Problem 3: Double-counting when combining BoneDrive + RootMotion

If both are active at once:
- BoneDrive: Hips bone Transform = pose (lift +5.6 Y)
- RootMotion: HRP CFrame += pose (lift +5.6 Y)
- Visually Hips world = HRP + bone = **+11.2 Y (DOUBLE)**

**SmartMotion's workaround**: the `RootBone` setting in BoneDrive — for the named
bone **only rotation** is applied (translation is handled by HRP RootMotion).
Default `"mixamorig:Hips"` for Mixamo.

### Problem 4: Bone.Transform doesn't replicate server→client

If you run BoneDrive on the server, clients see a T-pose.

**SmartMotion's workaround**: BoneDrive **must** run in a LocalScript. HRP motion,
on the other hand, runs on the server (CFrame replicates server→client).

### Problem 5: HRP.CFrame doesn't replicate client→server for NPCs

If you move an NPC's HRP from the client, the server won't accept it (server-owned).

**SmartMotion's workaround**: with `AnchorRoot = true` the server anchors the HRP,
which bypasses network ownership — all clients receive the CFrame updates.

---

## Architecture

```
┌──────────────────────────────────┐                      ┌──────────────────────────────────┐
│  CLIENT                          │                      │  SERVER                          │
│  StarterPlayerScripts.LocalScript│                      │  ServerScriptService.            │
│                                  │                      │  SmartMotionRunner               │
│  • Captures input (E)            │   RemoteEvent        │                                  │
│  • Sends signal to server        │ ──FireServer(mode)─> │  • Receives the signal           │
│                                  │                      │  • Starts HRP root motion        │
│                                  │ <─FireAllClients()── │  • Sends "start"/"stop" to clients│
│  • On "start": BoneDrive         │                      │                                  │
│    drives bones locally          │                      │  Mode = "RootMotion"             │
│    Skipping Hips translation     │                      │  AnchorRoot = true               │
│    (keeps Hips rotation)         │                      │  RotationMode = "None"           │
│                                  │                      │                                  │
│  Mode = "BoneDrive"              │                      │                                  │
│  RootBone = "mixamorig:Hips"     │                      │                                  │
└──────────────────────────────────┘                      └──────────────────────────────────┘
        │                                                          │
        │  Bone.Transform                                          │  HumanoidRootPart.CFrame
        │  (local, does NOT replicate)                             │  (replicates server→client)
        ▼                                                          ▼
   ┌─────────────────────────────────────────────────────────────────┐
   │                       observer (NPC Model)                      │
   │                                                                 │
   │   HumanoidRootPart [MeshPart] ←── server moves the CFrame      │
   │      └─ mixamorig:Hips [Bone] ←── client keeps translation at  │
   │                                    identity (but applies rot)   │
   │            └─ mixamorig:Spine [Bone]                            │
   │                  └─ ... 54 bones ←── each client drives        │
   │                                       Bone.Transform locally    │
   └─────────────────────────────────────────────────────────────────┘
```

### Why this split

Two approaches are mathematically equivalent:

| Approach | Bones | HRP | Visual | Collision |
|---|---|---|---|---|
| A (used) | rotation only at root | translates per bake | identical to Anim Editor | follows body |
| B | full pose | static | identical to Anim Editor | stays at start |

Both give the same visual (provable by component decomposition of the CFrame).
Approach A is chosen because **the HRP collision follows the body** — important for
jumps and climbing, so the capsule ends up where the body visually is.

---

## Files

Repository layout:

| Repo path | Purpose |
|---|---|
| `src/init.luau` | ModuleScript `SmartMotion` — public API (façade) |
| `src/Player.luau` | Motion loops: RootMotion + BoneDrive |
| `src/RigAdapter.luau` | Rig abstraction (R15 / R6 / Mixamo / custom) |
| `src/MarkerCodec.luau` | Encode/decode of root-motion markers |
| `examples/server/SmartMotionRunner.server.luau` | Example: server HRP motion + warmup |
| `examples/client/SmartMotionController.client.luau` | Example: client BoneDrive + input + warmup |
| `plugin/SmartMotionBaker.server.luau` | Studio plugin: marker baker |
| `install-plugin.luau` | `lune run install-plugin` local plugin installer |
| `plugin.project.json` | Rojo project used to build the plugin file |
| `docs/` | [TUTORIAL](docs/TUTORIAL.md) · [WORKFLOW](docs/WORKFLOW.md) · [REFERENCE](docs/REFERENCE.md) · [INDEX](docs/INDEX.md) |

At runtime (after `wally install` + Rojo):

| Instance | Class | Purpose |
|---|---|---|
| `ReplicatedStorage.Packages.SmartMotion` | ModuleScript | Public API (shared) |
| `ReplicatedStorage.SmartMotionToggle` | RemoteEvent | Client↔Server signal |
| `ServerScriptService.*` | Script | Server HRP motion (translation) |
| `StarterPlayer.StarterPlayerScripts.*` | LocalScript | Client BoneDrive (visual) + input |
| `%LOCALAPPDATA%\Roblox\Plugins\SmartMotionBaker.rbxmx` | LocalPlugin | Marker baker |

---

## Quick start

1. Add the package (Wally) + the scripts from [examples/](examples/) into a place with a skinned-mesh NPC named `observer` (details — [docs/TUTORIAL.md](docs/TUTORIAL.md)).
2. F5 (Play Solo).
3. The Output should show:
   ```
   [Server] SmartMotion warmup complete
   [Client] SmartMotion warmup complete (hidden)
   [Server] SmartMotionRunner ready. E = full root motion, Q = in-place only
   ```
4. The character stands in a T-pose (warmup happened invisibly).
5. **E** → full root motion: HRP moves, body animates, exactly like the Animation Editor.
6. **Q** → in-place: HRP stays put, body dances in place.

---

## Next

- [Integrate into your game](docs/TUTORIAL.md) — install via Wally + server/client/RemoteEvent
- [Add a new animation](docs/WORKFLOW.md) — full step-by-step guide
- [API reference + options](docs/REFERENCE.md) — all settings, methods, formats
- [Troubleshooting](docs/REFERENCE.md#troubleshooting) — common bugs
- [Plugin installation](plugin/INSTALL.md) — one-command Studio Local Plugin
- [All documentation](docs/INDEX.md)
