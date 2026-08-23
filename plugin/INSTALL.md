# SmartMotion Baker — plugin installation

🌐 **English** · [Русский](INSTALL.ru.md)

The plugin is a **local file** in Studio's plugins folder, not part of the project.

## Installation

From the repository root:

```powershell
lune run install-plugin
```

This builds `plugin/SmartMotionBaker.server.luau` with Rojo and writes:

```text
%LOCALAPPDATA%\Roblox\Plugins\SmartMotionBaker.rbxmx
```

Restart Studio, or disable/enable the plugin if Studio is already open.

## Manual installation

Use this only if you cannot run the installer.

### 1. Open the plugins folder

In Studio: **File → Advanced → Open Plugins Folder**.

On Windows this is usually `%LOCALAPPDATA%\Roblox\Plugins\`.

### 2. Create a `Script` with the plugin code

1. In Studio open any empty baseplate.
2. In the Explorer insert a `Script` into `ServerStorage` (temporarily).
3. Open the Script and delete everything in it.
4. Paste the code from [SmartMotionBaker.server.luau](./SmartMotionBaker.server.luau).
5. **Right-click the Script → "Save as Local Plugin…"**
6. File name: `SmartMotionBaker.rbxmx`. Save it into the plugins folder that opened.
7. Delete the temporary Script from ServerStorage — the plugin is now installed.

### 3. Restart Studio

A **SmartMotion** toolbar with a **SmartMotion Baker** button appears at the top.

## Usage

See [WORKFLOW.md](../docs/WORKFLOW.md#step-3--bake-the-markers-only-if-you-need-hrp-motion).

## Plugin options

| Option | What | Default |
|---|---|---|
| **Target bone** | Where to take root motion from | empty (auto: `mixamorig:Hips`) |
| **Resample Hz** | Marker density | `0` (original keyframes only) |
| **Zero first frame** | First frame = (0,0,0) | ✓ |
| **Close loop** | Snaps the last frame to the first | ✗ (enable for looping) |
| **Strip old markers** | Clears previous SM markers | ✓ |

> The `LockY`, `Power`, `YOffset` options are **runtime settings** (in code, not in
> the plugin). Change them without re-baking. See [REFERENCE.md#settings](../docs/REFERENCE.md#settings).

## Updating the plugin

Run `lune run install-plugin` again from the repository root.

Manual fallback:

1. Open `SmartMotionBaker.rbxmx` directly in Studio (double-click it in the file
   explorer → it opens in a new Studio tab).
2. Replace the Script's content with the new version.
3. **Ctrl+S** → the plugin reloads automatically.
4. Sometimes you need **Plugins → Manage Plugins → Disable/Enable** or a Studio restart.

## Removal

Delete `SmartMotionBaker.rbxmx` from the plugins folder. Restart Studio.

## Where the plugin source lives

Latest version: [SmartMotionBaker.server.luau](./SmartMotionBaker.server.luau) in this folder.
