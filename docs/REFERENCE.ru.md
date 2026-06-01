# SmartMotion Reference

🌐 [English](REFERENCE.md) · **Русский**

Полный API, опции, форматы данных, troubleshooting, математика.

---

## API

### `SmartMotion.new(adornee, animation, settings) → Player`

Создаёт инстанс плеера для анимации.

**Параметры**:
- `adornee: Instance` — обычно `Model` персонажа (с `Humanoid` внутри).
  Может быть и `BasePart` или `Model` без Humanoid (используется
  `AnimationController`).
- `animation: Animation | string` — `Animation` инстанс или строка
  `"rbxassetid://..."`.
- `settings: Settings?` — таблица опций (см. ниже).

**Возвращает**: объект Player с методами `:Play()`, `:Stop()`, `:Pause()`,
`:Resume()`, `:Destroy()`, `:AdjustSpeed()`, событие `.Finished`.

### `SmartMotion.preload(animation)`

Заранее подгрузить **markers + bone pose data** в кэш. Использовать при
инициализации чтобы первый `:Play()` не лагнул.

```lua
SmartMotion.preload("rbxassetid://...")
```

### `SmartMotion.hasRootMotion(animation) → boolean`

Проверяет есть ли в анимации запеченные SM маркеры.

### `Player.loadMarkers(animationId)` (internal но public)

Грузит markers в кэш. `SmartMotion.preload` это уже вызывает.

### `Player.loadBoneData(animationId)` (internal но public)

Грузит pose data для всех bones в кэш. `SmartMotion.preload` это уже вызывает.

### `Player.getRootBoneEndDelta(animationId, boneName?) → CFrame`

Возвращает CFrame дельта корневой кости между первым и последним keyframe.
Используется когда нужно знать "куда финально должно прибыть HRP" — например
для снапа на target после Finished.

`boneName` default `"mixamorig:Hips"`.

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

| Значение | Что делает |
|---|---|
| `"Auto"` | Если есть SM маркеры → `RootMotion`. Иначе → `InPlace`. |
| `"InPlace"` | Только запускает AnimationTrack. Полагается на работающий animator (не подходит для скинд-меш). |
| `"RootMotion"` | Двигает HRP по запеченным маркерам. Не трогает bones. |
| `"BoneDrive"` | Не запускает Track. Сам читает pose data и каждый кадр выставляет `Bone.Transform`. |

**Стандартный setup для Mixamo скинд-меш**:
- Server-side: `RootMotion`
- Client-side: `BoneDrive` с `RootBone = "mixamorig:Hips"`

### `RotationMode: "PerFrame" | "Smooth" | "None"`

Управляет как HRP получает rotation из маркеров (только в `RootMotion` mode).

| Значение | Когда использовать |
|---|---|
| `"PerFrame"` | Каждый кадр HRP крутится по pose rotation. **Не рекомендуется** для Mixamo — bones уже крутят корпус, получите double-spin. |
| `"Smooth"` | Только финальный orientation drift, размазанный линейно. Полезно для walk с поворотом. |
| `"None"` | HRP не крутится. **Default для Mixamo** — bones сами рисуют все повороты через rotation у Hips. |

### `RootBone: string?` (BoneDrive only)

Имя кости чей **translation** обрабатывается через HRP RootMotion (не через
BoneDrive). Только **rotation** этой кости применяется в BoneDrive.

| Значение | Поведение |
|---|---|
| `nil` (default) | `"mixamorig:Hips"` |
| `"mixamorig:Hips"` | Стандарт для Mixamo. Skip translation, keep rotation. |
| `""` (пустая) | Драйв ВСЕ bones полностью (включая Hips translation). Используй для in-place mode когда HRP не двигается. |
| `"Hips"` / `"Root"` / etc. | Для не-Mixamo ригов. |

### `AnchorRoot: boolean`

Анкорит HRP перед motion loop, восстанавливает после.

**Обязательно для NPC** (server-side) — anchored CFrame writes реплицируются
клиентам нормально, без network ownership конфликтов.

Для player character: не нужно (player owns свой HRP).

### `LockY: boolean`

Зануляет вертикальный компонент HRP delta каждый кадр. Использовать для:
- Locomotion (walk/run) где character идёт по полу
- Dance со step'ами

**Не использовать**: прыжки, climb со взлётом — нужна вертикаль.

### `DisableMovement: boolean`

Ставит `Humanoid.WalkSpeed = 0` на время анимации. Восстанавливает после.
Полезно чтобы стандартный walk не конкурировал с root motion.

### `Power: number` (default `1`)

Множитель на позиционную delta. `2` = в 2 раза дальше. `0.5` = в 2 раза ближе.

### `YOffset: number` (default `0`)

Доп смещение по Y. Можно использовать чтобы поднять character во время анимации.

### `Looped: boolean?`

Override animation's Looped flag. Если nil — использует то что в анимации.

### `FadeIn: number` (default `0.1`)
### `FadeOut: number` (default `0.1`)

Времена fade для AnimationTrack (не влияет на BoneDrive).

### `Priority: Enum.AnimationPriority?`

Priority для AnimationTrack. Использовать `Action4` для самых важных.
Не влияет на BoneDrive.

### `UpdateStep: "Heartbeat" | "RenderStepped" | "Stepped"` (default `Heartbeat`)

Какой RunService event использовать для motion loop. `Heartbeat` норма.
`RenderStepped` для визуально-критичных эффектов (плавнее, но дороже).

### `UseRotation: boolean?` (legacy)

`false` = эквивалент `RotationMode = "None"`. Лучше использовать `RotationMode`.

### `RotationScale: number?` (default `1`)

Множитель на rotation magnitude. `0.5` = пол-ротации. `0` = no rotation.

---

## Player object methods

### `:Play(speed: number?, yield: boolean?)`

Запускает анимацию.
- `speed` — множитель скорости (default 1).
- `yield` — если true, метод блокируется до конца анимации.

### `:Stop(fadeOut: number?)`

Останавливает. `fadeOut` — переопределяет `FadeOut`.

### `:Pause()` / `:Resume()`

Через `Track:AdjustSpeed(0)` / `AdjustSpeed(1)`.

### `:AdjustSpeed(speed: number)`

Меняет скорость на лету.

### `:Destroy()`

Останавливает, дисконнектит все события, освобождает ресурсы.

### `.Finished: RBXScriptSignal`

Файрится когда трек закончился (или BoneDrive дошёл до конца длительности).

### `.IsPlaying: boolean`
### `.HasRootMotion: boolean`
### `.Track: AnimationTrack`
### `.Markers: { RawMarker }`
### `.Rig: RigAdapter.Handle`

Состояние/ссылки для прямого доступа.

---

## Marker format

Запеченные маркеры это `Keyframe` инстансы с именами `SM;<csv>`:

| Длина CSV | Формат | Описание |
|---|---|---|
| 3 | `px,py,pz` | Только позиция |
| 4 | `px,py,pz, yawDeg` | Позиция + yaw |
| 6 | `px,py,pz, pitchDeg,yawDeg,rollDeg` | Позиция + Euler XYZ (legacy, gimbal lock) |
| 7 | `px,py,pz, axisX,axisY,axisZ, angleDeg` | Позиция + axis-angle (default) |
| 12 | `px,py,pz, m11..m33` | Позиция + полная матрица (lossless) |

Плагин пишет формат 7 (axis-angle). MarkerCodec умеет декодировать все 5.

---

## Несколько NPC и анимаций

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

-- Триггеры:
SomePrompt.Triggered:Connect(function()
    RemoteEvent:FireServer("start", "observer", "dance")
end)
```

---

## Warmup pattern

Roblox engine при первом Play на риге выполняет много "впервые":
- `animator:LoadAnimation(anim)` загружает asset
- Bone instance lookups (54 `FindFirstChild` для скинд-меша)
- Skinned mesh skinning state init
- Heartbeat callback overhead на новых connections
- physics state на anchor

Эти overhead'ы суммарно ms — заметны как "странность" / jitter в первом Play.

**Решение**: невидимый warmup при инициализации.

### Server warmup (invisible)

```lua
SmartMotion.preload(animId)

do
    -- InPlace mode не двигает HRP визуально, но загружает animator track в кэш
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
    hrp.LocalTransparencyModifier = 1  -- скрыть только локально, не реплицируется

    local warmup = SmartMotion.new(npc, animId, {
        Mode = "BoneDrive", RootBone = "",
    })
    warmup:Play()
    task.wait(0.1)  -- ~6 frames warmup
    warmup:Destroy()

    hrp.LocalTransparencyModifier = 0  -- восстановить видимость
end)
```

После warmup character виден в T-pose. Первый user-triggered Play
использует уже горячие кэши.

---

## Troubleshooting

### Character стоит на месте, не двигается

**Проверь**:
- Server-side SmartMotion запускается? В Output `[Server] FULL mode...`?
- `AnchorRoot = true` в settings? Без него server не сможет перетереть client physics.
- `Mode = "RootMotion"` или `"Auto"` (не `"InPlace"`)?
- В анимации есть SM маркеры? Запускай через плагин **Diagnose**.

### Character двигается но в T-pose

Client не запустил BoneDrive.

**Проверь**:
- Это **LocalScript** в `StarterPlayerScripts`, не Script?
- RemoteEvent зафайрил `"start"` с сервера?
- `Mode = "BoneDrive"` в клиентских settings?

### Body визуально в 2 раза больше двигается чем должен (DOUBLE)

`RootBone` не выставлен в BoneDrive, и одновременно server делает RootMotion.

**Решение**: в client settings `RootBone = "mixamorig:Hips"` для full mode.
Это скипает Hips translation в BoneDrive — HRP RootMotion handles это.

### Body не делает 180/360 поворотов в dance

`RootBone = ""` для inplace mode → драйв все bones. Если для full mode body
не крутится — проверь что `RootBone = "mixamorig:Hips"` (не `""` и не nil).
SmartMotion сам применяет rotation для root bone, translation skip'ится.

### Первый Play "странный" / jittery, последующие точные

Warmup не сделан или не сработал.

**Проверь**:
- На server **И** client есть warmup код после `SmartMotion.preload(animId)`?
- Server warmup — `Mode = "InPlace"` (не RootMotion, чтобы HRP не двигался)
- Client warmup — `LocalTransparencyModifier = 1` перед warmup, восстановить после

### Character всплывает вверх с каждой анимацией

Y компонент HRP delta накапливается.

**Решение**: `LockY = true` в **server** settings. Зануляет Y на лету.

### Character крутится "пропеллером" / случайно

HRP получает rotation которое уже handles bones.

**Решение**: `RotationMode = "None"` в **server** settings. Bones делают все
повороты, HRP не дублирует.

### Стопы по воздуху при ходьбе

Hips bone bobbing применяется к HRP → HRP подпрыгивает → ноги в воздухе.

**Решение**: `LockY = true`.

### Прыжок не лифтит character

`LockY = true` блокирует вертикальное движение.

**Решение**: для прыжков `LockY = false`.

### Анимация дрейфит с каждым циклом (loop)

Net displacement между первым и последним кадром не нулевой.

**Решение**: при бейке включи ✅ **Close loop**.

### Несколько игроков видят разные анимации

BoneDrive должен работать на каждом клиенте.

**Проверь**:
- BoneDrive в LocalScript (`StarterPlayer.StarterPlayerScripts`)
- `RemoteEvent:FireAllClients()` (не `FireClient` для одного)

### Bone не найден (`bone: nil` в Output плагина)

**Проверь**:
- Имя кости правильное? Mixamo обычно с `mixamorig:` префиксом.
- Используй **Diagnose** в плагине — покажет какие кости есть.
- Оставь поле **Target bone** пустым — auto-detect.

### Climb / прыжок: collision не на блоке

Bone делает Y движение, HRP едет за ним по бейку — но точная высота
зависит от того насколько pose Y совпадает с block height.

**Опции**:
- Подкрутить `Power` (например `0.8`) для приближения
- В Finished snap HRP на нужную позицию вручную
- Использовать `Player.getRootBoneEndDelta(animId)` чтобы знать куда HRP прибудет

---

## Известные ограничения

1. **Animator не работает на скинд-меш Mixamo ригах** в текущей версии Roblox.
   BoneDrive решает.

2. **Bone.Transform не реплицируется**. BoneDrive должен быть в LocalScript.

3. **Roblox bone hierarchy `Bone.WorldCFrame` не отражает Transform каскад** —
   `Spine.WorldCFrame` показывает rest pose даже когда `Hips.Transform`
   повёрнут. **Визуально** работает (skinning render'ит правильно), но если
   читаете `Bone.WorldCFrame` для другой логики — получите stale значения.

4. **`Slerp` interpolation в `CFrame:Lerp`** всегда takes shortest path. Для
   анимаций с rotation > 180° между двумя соседними маркерами интерполяция
   пойдёт не туда. **Решение**: увеличить **Resample Hz** в плагине (60-120).

5. **Bake не учитывает bone hierarchy** — только pose data одной кости.
   Для деривации rotation составной (из нескольких bones по цепочке) — bake
   даёт приближение.

6. **Collision в T-pose**: коллизия HRP MeshPart основана на rest pose, не
   обновляется при animation. Capsule всегда той же формы что T-pose.

---

## Глубокая математика

### Почему "HRP translation + BoneDrive skip Hips translation" корректно

В Animation Editor preview HRP at world identity:
```
Hips world = HRP * Hips_rest * pose_full
           = identity * Hips_rest * pose_full
           = Hips_rest * pose_full
```

В Runtime с Option A:
```
Hips world = HRP_moved * Hips_rest * pose_rotation_only
           = (identity * pose_translation) * Hips_rest * pose_rotation_only
           = pose_translation * Hips_rest * pose_rotation_only

Если разложить pose_full = pose_translation * pose_rotation:
Anim Editor Hips world = Hips_rest * pose_translation * pose_rotation
Runtime A Hips world   = pose_translation * Hips_rest * pose_rotation_only
```

Для упрощения предположим Hips_rest коммутирует с pose_translation
(в основном так — translation matrix * rotation matrix не зависит от порядка
для pure translation). Тогда они равны.

В практике для Mixamo skin это работает идеально.

### Bone-level композиция в BoneDrive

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

`pose - pose.Position` это CFrame trick: вычитает translation, оставляет
rotation. Результат = pure rotation CFrame.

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

`baselineCF * offsetAt(t)` композирует delta поверх стартовой позы. На
повторяющихся loop'ах baseline накапливается чтобы анимация продолжалась
с того места где закончилась (для walk-like анимаций).
