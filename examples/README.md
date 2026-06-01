# SmartMotion — examples

🌐 **English** · [Русский](README.ru.md)

A working "server + client + RemoteEvent" integration, extracted from the live place.
This is **reference code** that [docs/TUTORIAL.md](../docs/TUTORIAL.md) is built on —
open the tutorial for a step-by-step walkthrough.

| File | Where to put it | Class |
|---|---|---|
| [server/SmartMotionRunner.server.luau](./server/SmartMotionRunner.server.luau) | `ServerScriptService` | `Script` |
| [client/SmartMotionController.client.luau](./client/SmartMotionController.client.luau) | `StarterPlayer.StarterPlayerScripts` | `LocalScript` |

## What it needs to run

1. **The SmartMotion package** installed via Wally → lives at `ReplicatedStorage.Packages.SmartMotion`
   (see [../docs/TUTORIAL.md](../docs/TUTORIAL.md#1-install-via-wally)).
2. **A RemoteEvent** named `SmartMotionToggle` in `ReplicatedStorage`
   (the tutorial shows how to create it at runtime or in `*.project.json`).
3. **An NPC model** in `Workspace` named per the `NPC_NAME` constant (default `observer`).
   It's a skinned-mesh rig (Mixamo) with `HumanoidRootPart` = `MeshPart` and bones inside.
4. **An AnimationId** in the `animId` constant — for root motion with **baked SM markers**
   (how to bake — [../docs/WORKFLOW.md](../docs/WORKFLOW.md)).

Both scripts have a `-- ⚙️ CONFIGURE:` block at the top — change `NPC_NAME` and `animId`
to your own. The values **must match** on the server and the client.

## Controls (as in the extracted example)

| Key | What it does |
|---|---|
| **E** | `full` — bones + HRP physically moves (full root motion) |
| **Q** | `inplace` — bones only, HRP stays put (dance in place) |

Pressing again stops it (toggle).

## Mount in Rojo (optional, for testing)

In your `*.project.json`:

```jsonc
{
  "ServerScriptService": {
    "$path": "path/to/examples/server"
  },
  "StarterPlayer": {
    "StarterPlayerScripts": {
      "$path": "path/to/examples/client"
    }
  }
}
```

The package itself is mounted separately from `Packages` (Wally installs it). Details —
in the [tutorial](../docs/TUTORIAL.md).
