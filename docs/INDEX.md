# SmartMotion Documentation

🌐 **English** · [Русский](INDEX.ru.md)

Full documentation for SmartMotion — root motion + bone-driven animation in Roblox.

## Files

| File | What's inside |
|---|---|
| [../README.md](../README.md) | System overview, why it exists, architecture, quick start |
| [TUTORIAL.md](./TUTORIAL.md) | **How to use it in a real game** (server + client + RemoteEvent), from Wally install to triggers |
| [WORKFLOW.md](./WORKFLOW.md) | Step-by-step guide: add a new animation from FBX to a working NPC |
| [REFERENCE.md](./REFERENCE.md) | API reference: all options, methods, data formats, troubleshooting, math |
| [../plugin/INSTALL.md](../plugin/INSTALL.md) | Installing the SmartMotion Baker plugin in Studio |
| [../plugin/SmartMotionBaker.server.luau](../plugin/SmartMotionBaker.server.luau) | Plugin source (latest version) |
| [../examples/](../examples/) | Ready-made server/client scripts the TUTORIAL is built on |

## Where to start

1. **Never used this before?** → [../README.md](../README.md) to understand why
2. **Want to wire it into your game?** → [TUTORIAL.md](./TUTORIAL.md)
3. **Want to add an animation?** → [WORKFLOW.md](./WORKFLOW.md)
4. **Something's not working?** → [REFERENCE.md#troubleshooting](./REFERENCE.md#troubleshooting)
5. **What options are there?** → [REFERENCE.md#settings](./REFERENCE.md#settings)
6. **Install the plugin?** → [../plugin/INSTALL.md](../plugin/INSTALL.md)

## Key things to remember

| What | Where |
|---|---|
| HRP motion (translation) | Server-side ([examples/server/SmartMotionRunner.server.luau](../examples/server/SmartMotionRunner.server.luau)) |
| Bone animation (visual) | Client-side ([examples/client/SmartMotionController.client.luau](../examples/client/SmartMotionController.client.luau)) |
| Root-motion markers | Baked by the plugin into the `KeyframeSequence` |
| Bone pose data | Read by the runtime directly (no bake needed) |
| **Double-count prevention** | Client BoneDrive: `RootBone = "mixamorig:Hips"` |
| **Smooth first Play** | Invisible warmup on server + client at init |

## Minimal setup (Mixamo character)

```lua
-- Server (physically moves the HRP):
SmartMotion.new(npc, animId, {
    Mode = "RootMotion",
    RotationMode = "None",
    LockY = true,
    AnchorRoot = true,
    DisableMovement = true,
}):Play()

-- Client (visually drives the bones):
SmartMotion.new(npc, animId, {
    Mode = "BoneDrive",
    RootBone = "mixamorig:Hips",  -- IMPORTANT: skip Hips translation
}):Play()
```

`RootBone = "mixamorig:Hips"` is critical — it tells BoneDrive **not** to apply
translation to the Hips bone (HRP RootMotion handles it). Without it you get
double-counting and the character moves twice as far visually.

## Architecture in one diagram

```
        CLIENT (E key)                              SERVER
              │                                       │
              │     RemoteEvent:FireServer(mode)      │
              ├──────────────────────────────────────>│
              │                                       │
              │                                       ▼
              │                              start HRP RootMotion
              │                              (AnchorRoot, no rot)
              │                                       │
              │     FireAllClients("start", mode)     │
              │<──────────────────────────────────────┤
              ▼                                       │
       start BoneDrive                                │
       (RootBone = Hips)                              │
              │                                       │
              │  bones drive everything except         │  HRP gets root motion
              │  Hips translation (HRP handles).      │  delta from baked markers
              │  Hips rotation IS applied.            │
              ▼                                       ▼
       ┌──────────────────────────────────────────────┐
       │              observer NPC                     │
       │   HRP (server-driven via anchored CFrame)    │
       │     └─ Hips bone (rotation from client)      │
       │           └─ child bones (full from client)  │
       └──────────────────────────────────────────────┘
```
