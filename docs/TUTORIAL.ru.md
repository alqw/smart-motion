# SmartMotion — как использовать в реальной игре

🌐 [English](TUTORIAL.md) · **Русский**

Пошаговый туториал: поднять SmartMotion в боевой игре по схеме
**сервер + клиент + RemoteEvent** — ровно так, как он уже работает в тестовом
плейсе. В конце NPC анимируется визуально точь-в-точь как в Animation Editor
preview **и** физически едет по миру.

Готовые скрипты из этого туториала лежат в [../examples/](../examples/).

---

## 0. Как это работает (в трёх строках)

1. **Сервер** двигает `HumanoidRootPart` (root motion). `CFrame` реплицируется
   server→client, поэтому позицию видят все.
2. **Клиент** крутит кости (`Bone.Transform`). Это **не реплицируется** с сервера —
   значит каждый клиент обязан анимировать кости у себя локально.
3. **RemoteEvent** — мост: клиент жмёт кнопку → говорит серверу; сервер стартует
   HRP-motion → командует всем клиентам запустить BoneDrive.

```
        CLIENT (нажал E)                            SERVER
              │   RemoteEvent:FireServer("full")      │
              ├──────────────────────────────────────>│
              │                                       ▼
              │                          SmartMotion RootMotion
              │                          (двигает HRP, AnchorRoot)
              │   FireAllClients("start","full")      │
              │<──────────────────────────────────────┤
              ▼                                       │
   SmartMotion BoneDrive                              │  HRP.CFrame
   (RootBone="mixamorig:Hips")                        │  реплицируется
              │  крутит все кости, у Hips — только     │  на всех клиентов
              │  rotation (translation делает HRP)     ▼
              ▼
        NPC выглядит как в Animation Editor И едет по миру
```

> **Почему split, а не «всё на сервере»?** `Bone.Transform` не реплицируется. Если
> запустить BoneDrive на сервере — клиенты увидят T-pose. А `HRP.CFrame` наоборот
> прекрасно реплицируется. Отсюда разделение: **translation → сервер, bones → клиент.**
> Подробнее и с математикой — в [REFERENCE.md](./REFERENCE.ru.md#глубокая-математика).

---

## 1. Установка через Wally

SmartMotion — Wally-пакет, `realm = "shared"`, без зависимостей.

### 1.1 Добавь в `wally.toml` своего проекта

```toml
[dependencies]
SmartMotion = "alqw/smartmotion@0.1.0"
```

### 1.2 Поставь

```sh
wally install
```

Появится `Packages/SmartMotion` (линк на реальный код в `Packages/_Index/`).

### 1.3 Смонтируй `Packages` в Rojo

В `default.project.json` (если ещё не сделано):

```jsonc
"ReplicatedStorage": {
  "Packages": { "$path": "Packages" }
}
```

Теперь в Studio пакет живёт в `ReplicatedStorage.Packages.SmartMotion`.

### 1.4 (Опционально) типы для luau-lsp

```sh
rojo sourcemap default.project.json -o sourcemap.json
wally-package-types --sourcemap sourcemap.json Packages/
```

### 1.5 Подключение в коде

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
```

> Без Wally / без Rojo? Можно просто положить папку `src` как ModuleScript
> `SmartMotion` в `ReplicatedStorage` (`init.luau` → сам ModuleScript, остальные —
> дети). Дальше всё идентично.

---

## 2. Что должно быть в игре

| Нужно | Где | Зачем |
|---|---|---|
| `SmartMotion` (модуль) | `ReplicatedStorage.Packages` | shared API для сервера и клиента |
| `SmartMotionToggle` (RemoteEvent) | `ReplicatedStorage` | мост клиент↔сервер |
| NPC-модель | `Workspace` | кого анимируем (скинд-меш риг) |
| AnimationId с SM-маркерами | — | для root motion (как запечь — [WORKFLOW.md](./WORKFLOW.ru.md)) |

---

## 3. Шаг 1 — создать RemoteEvent

Любой из вариантов.

### Вариант A (рекомендуется): в рантайме на сервере

Портативно, не зависит от структуры project-файла. В начале серверного скрипта:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local toggle = ReplicatedStorage:FindFirstChild("SmartMotionToggle")
if not toggle then
    toggle = Instance.new("RemoteEvent")
    toggle.Name = "SmartMotionToggle"
    toggle.Parent = ReplicatedStorage
end
```

Клиент его берёт через `:WaitForChild("SmartMotionToggle")`.

### Вариант B: декларативно в Rojo

```jsonc
"ReplicatedStorage": {
  "SmartMotionToggle": { "$className": "RemoteEvent" },
  "Packages": { "$path": "Packages" }
}
```

---

## 4. Шаг 2 — серверный скрипт

`ServerScriptService` → `Script`. Полная версия:
[examples/server/SmartMotionRunner.server.luau](../examples/server/SmartMotionRunner.server.luau).
Разбор ключевых кусков:

### 4.1 Конфиг + preload + warmup

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
local NPC_NAME = "observer"                      -- ⚙️ имя своей NPC-модели
local animId = "rbxassetid://124447995685765"    -- ⚙️ свой анимации id

local RemoteEvent = ReplicatedStorage:WaitForChild("SmartMotionToggle")
local npc = Workspace:WaitForChild(NPC_NAME)

SmartMotion.preload(animId)  -- прогреть кэши маркеров и pose data

-- невидимый warmup: грузит animator track, не двигая HRP
do
    local warmup = SmartMotion.new(npc, animId, { Mode = "InPlace" })
    warmup:Play(); task.wait(0.05); warmup:Destroy()
end
```

`preload` + warmup убирают «дёрганье» при самом первом `Play` (Roblox впервые
грузит ассет, делает skinning init и т.п.). Подробнее — [REFERENCE.md#warmup-pattern](./REFERENCE.ru.md#warmup-pattern).

### 4.2 Старт root motion (режим `full`)

```lua
RemoteEvent:FireAllClients("start", "full")  -- скажи клиентам запустить BoneDrive

currentMotion = SmartMotion.new(npc, animId, {
    Mode = "RootMotion",      -- двигаем HRP по запечённым маркерам
    RotationMode = "None",    -- HRP не крутим — повороты рисуют кости (иначе double-spin)
    LockY = false,            -- true = прижать к полу (walk/run); false = разрешить Y (прыжок/climb)
    AnchorRoot = true,        -- ОБЯЗАТЕЛЬНО для NPC: anchored CFrame реплицируется без конфликтов ownership
    DisableMovement = true,   -- Humanoid.WalkSpeed = 0 на время анимации
})
currentMotion:Play()
currentMotion.Finished:Connect(function() stop() end)
```

Ключевые настройки и почему — [REFERENCE.md#settings](./REFERENCE.ru.md#settings).

### 4.3 Приём сигнала от клиента (тоггл)

```lua
RemoteEvent.OnServerEvent:Connect(function(player, mode)
    if currentMode then
        stop()                  -- уже играет → второй раз = стоп
    else
        start(mode or "full")
    end
end)
```

> Это пример без проверок прав. В реальной игре провалидируй `player`/`mode`
> на сервере (анти-чит): кто и что имеет право запускать.

---

## 5. Шаг 3 — клиентский LocalScript

`StarterPlayer.StarterPlayerScripts` → `LocalScript`. Полная версия:
[examples/client/SmartMotionController.client.luau](../examples/client/SmartMotionController.client.luau).

### 5.1 Конфиг + скрытый warmup

```lua
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
local NPC_NAME = "observer"                      -- ⚙️ те же значения, что на сервере
local animId = "rbxassetid://124447995685765"

local RemoteEvent = ReplicatedStorage:WaitForChild("SmartMotionToggle")
local npc = Workspace:WaitForChild(NPC_NAME)

SmartMotion.preload(animId)

task.spawn(function()
    repeat task.wait() until npc:FindFirstChild("HumanoidRootPart")
    local hrp = npc.HumanoidRootPart
    hrp.LocalTransparencyModifier = 1            -- спрятать только у себя (не реплицируется)
    local warmup = SmartMotion.new(npc, animId, { Mode = "BoneDrive", RootBone = "" })
    warmup:Play(); task.wait(0.1); warmup:Destroy()
    hrp.LocalTransparencyModifier = 0            -- вернуть видимость
end)
```

### 5.2 Ввод → серверу

```lua
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.E then
        RemoteEvent:FireServer("full")     -- bones + HRP едет
    elseif input.KeyCode == Enum.KeyCode.Q then
        RemoteEvent:FireServer("inplace")  -- только bones, HRP стоит
    end
end)
```

### 5.3 Команда сервера → запустить BoneDrive локально

```lua
RemoteEvent.OnClientEvent:Connect(function(action, mode)
    if action == "start" then
        if boneMotion then boneMotion:Destroy() end
        boneMotion = SmartMotion.new(npc, animId, {
            Mode = "BoneDrive",
            RootBone = "mixamorig:Hips",  -- КРИТИЧНО: Hips translation делает HRP (сервер),
                                          -- здесь применяем только rotation Hips → нет double-counting
        })
        boneMotion:Play()
    elseif action == "stop" then
        if boneMotion then boneMotion:Destroy(); boneMotion = nil end
    end
end)
```

> `RootBone = "mixamorig:Hips"` — самая частая причина багов, если забыть. Без него,
> когда сервер уже двигает HRP, кость Hips тоже добавит translation → персонаж уедет
> в 2 раза дальше. Для Mixamo всегда `"mixamorig:Hips"` в full-режиме.

---

## 6. Шаг 4 — привязать к реальному триггеру

Клавиша E/Q — для демки. В игре обычно `ProximityPrompt` / клик / зона:

```lua
-- LocalScript: открыл сундук / подошёл к NPC
prompt.Triggered:Connect(function()
    RemoteEvent:FireServer("full")
end)
```

Сервер обрабатывает `OnServerEvent` так же — логика старта/стопа не меняется.
Несколько NPC и разных анимаций — паттерн в
[REFERENCE.md#несколько-npc-и-анимаций](./REFERENCE.ru.md#несколько-npc-и-анимаций).

---

## 7. NPC vs персонаж игрока

| | NPC (server-owned) | Персонаж игрока |
|---|---|---|
| Кто двигает HRP | **Сервер** | Клиент-владелец (или сервер) |
| `AnchorRoot` | **`true`** (иначе CFrame не перетрёт physics ownership) | обычно `false` (игрок владеет своим HRP) |
| BoneDrive | На **каждом** клиенте (`FireAllClients`) | Как минимум у владельца; для других — `FireAllClients` |

Для **своего** персонажа можно крутить и HRP, и кости целиком на клиенте-владельце
(без RemoteEvent), но для честной репликации другим игрокам всё равно нужен
server-driven HRP + BoneDrive у всех — т.е. та же схема.

---

## 8. Чек-лист «завелось»

- [ ] `wally install` → есть `ReplicatedStorage.Packages.SmartMotion`
- [ ] `SmartMotionToggle` (RemoteEvent) в `ReplicatedStorage`
- [ ] NPC с именем = `NPC_NAME` в `Workspace`
- [ ] `animId` одинаковый на сервере и клиенте, маркеры запечены (для root motion)
- [ ] Сервер: `RootMotion` + `AnchorRoot=true` + `RotationMode="None"`
- [ ] Клиент: `BoneDrive` + `RootBone="mixamorig:Hips"` (для full)
- [ ] Warmup есть и на сервере, и на клиенте
- [ ] F5 → в Output `warmup complete` → нажал триггер → визуал точный с первого раза

Если что-то не так → [REFERENCE.md#troubleshooting](./REFERENCE.ru.md#troubleshooting)
(T-pose, double-движение, «пропеллер», всплытие по Y и т.д.).
