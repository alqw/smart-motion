# SmartMotion Workflow — добавление новой анимации

🌐 [English](WORKFLOW.md) · **Русский**

Полный пошаговый гайд от получения FBX до работающего NPC в игре.

---

## Шаг 0. Решить какой тип анимации

| Тип | Примеры | HRP motion? | Bake? |
|---|---|---|---|
| **In-place** | idle, emote, dance на месте | ❌ | ❌ |
| **In-place с body twist** | сальто на месте, стойка на руках, breakdance | ❌ | ❌ |
| **Direction locomotion** | walk forward, run, dash | ✅ | ✅ |
| **Dance с шагами по сцене** | dance с реальным перемещением | ✅ | ✅ |
| **Vertical motion** | прыжок, climb, скачок на платформу | ✅ | ✅ |
| **Complex turn + move** | поворот на 180° + шаг | ✅ | ✅ |

**Если "in-place"** — пропусти Шаг 3 (бейк не нужен).

---

## Шаг 1. Получить анимацию в Roblox

### Вариант A. Mixamo

1. Скачай FBX с [mixamo.com](https://mixamo.com).
2. В Studio открой **Mixamo Animation Importer** plugin.
3. Импорт FBX, выбери Target Skeleton.
4. Publish → получишь `rbxassetid://YOUR_ID`.

### Вариант B. Animation Editor

1. Открой **Animation Editor** в Studio.
2. Выбери rig.
3. Создай или отредактируй анимацию.
4. **File → Publish to Roblox** → получишь AssetId.

### Вариант C. Готовый AssetId

Для in-place анимаций этого хватает. Для root motion нужен `KeyframeSequence`
в Workspace (Шаг 2).

---

## Шаг 2. Получить KeyframeSequence в Workspace

Только для анимаций с бейком.

**Command Bar** в Studio:
```lua
local seq = game:GetService("KeyframeSequenceProvider")
    :GetKeyframeSequenceAsync("rbxassetid://YOUR_ID")
seq.Parent = workspace
```

---

## Шаг 3. Запечь маркеры (только если нужен HRP motion)

### 3.1 Открыть плагин

Toolbar → **SmartMotion** → **SmartMotion Baker**.

### 3.2 Выделить KeyframeSequence

В Explorer кликни на `KeyframeSequence`.

### 3.3 Настроить опции

| Опция | Что | Когда менять |
|---|---|---|
| **Target bone** | Откуда брать root motion | Оставь пустым (auto: `mixamorig:Hips` для Mixamo) |
| **Resample Hz** | Плотность маркеров | `0` для большинства. `60` для резких/сложных анимаций |
| **Zero first frame** | Первый кадр = (0,0,0) | Всегда ✓ |
| **Close loop** | Подгоняет последний кадр к первому | Только для **looping** анимаций |
| **Strip old markers** | Чистит предыдущие SM маркеры | Всегда ✓ перед ре-бейком |

> Опции `LockY`, `Power`, `YOffset` **отсутствуют в плагине** — они runtime
> настройки, см. [REFERENCE](./REFERENCE.ru.md#settings). Менять можно без
> ре-бейка.

### 3.4 Кликнуть Diagnose (опционально)

Покажет: длительность, кол-во кадров, какие bones имеют pose data.

### 3.5 Кликнуть BAKE

Output:
```
Baked 1 sequence(s):
 • dance: +202 markers [bone=mixamorig:Hips, dist=2.39 studs]
```

`dist` — максимальное смещение HRP. Должно соответствовать ожидаемому движению.

### 3.6 Опубликовать обратно

ПКМ по `KeyframeSequence` → **Save to Roblox…** → новый AssetId.

---

## Шаг 4. Подключить в код

Замени `animId` в **двух местах**:

### 4.1 ServerScriptService.SmartMotionRunner

```lua
local animId = "rbxassetid://NEW_ID"
```

### 4.2 StarterPlayer.StarterPlayerScripts.LocalScript

```lua
local animId = "rbxassetid://NEW_ID"
```

---

## Шаг 5. Настроить runtime опции по типу

### Категория: In-place (idle, dance на месте, сальто)

**Server**: не запускай SmartMotion вообще (или удали `start("full")` logic).

**Client** (LocalScript):
```lua
SmartMotion.new(npc, animId, {
    Mode = "BoneDrive",
    RootBone = "",  -- драйв все bones включая Hips
    DisableMovement = false,
}):Play()
```

### Категория: Walk / Run / Dance с шагами

**Server**:
```lua
SmartMotion.new(npc, animId, {
    Mode = "RootMotion",
    RotationMode = "None",      -- bones крутят корпус, HRP только translates
    LockY = true,               -- стопы на полу
    AnchorRoot = true,          -- replicates HRP CFrame клиентам
    DisableMovement = true,
}):Play()
```

**Client**:
```lua
SmartMotion.new(npc, animId, {
    Mode = "BoneDrive",
    RootBone = "mixamorig:Hips",  -- skip Hips translation (HRP handles)
    DisableMovement = false,
}):Play()
```

### Категория: Прыжок / climb (нужен взлёт по Y)

То же что walk/run, но **`LockY = false`** в server settings (разрешить
вертикальное движение).

### Категория: Цикличная анимация (loop forever)

При бейке: ✅ **Close loop**.

В runtime:
```lua
SmartMotion.new(npc, animId, {
    -- ... остальное
    Looped = true,
}):Play()
```

---

## Шаг 6. Warmup (один раз при инициализации)

Чтобы первый Play не "дёргался" / не выглядел странно — нужен invisible warmup.

**Server** (в `SmartMotionRunner` уже есть):
```lua
SmartMotion.preload(animId)

do
    local warmup = SmartMotion.new(npc, animId, { Mode = "InPlace" })
    warmup:Play(); task.wait(0.05); warmup:Destroy()
end
```

**Client** (в `LocalScript` уже есть):
```lua
SmartMotion.preload(animId)

task.spawn(function()
    repeat task.wait() until npc:FindFirstChild("HumanoidRootPart")
    local hrp = npc.HumanoidRootPart
    hrp.LocalTransparencyModifier = 1  -- hide локально
    local warmup = SmartMotion.new(npc, animId, {
        Mode = "BoneDrive", RootBone = "",
    })
    warmup:Play(); task.wait(0.1); warmup:Destroy()
    hrp.LocalTransparencyModifier = 0  -- restore
end)
```

> Если добавляешь новую анимацию — обнови `animId` constant, warmup сам подхватит.

---

## Шаг 7. Протестировать

1. F5 в Studio.
2. В Output жди `warmup complete`.
3. Character появляется в T-pose.
4. Нажми E (или твой триггер).
5. Должно работать сразу точно — никакого "first play странность".

Если что-то не так — [Troubleshooting](./REFERENCE.ru.md#troubleshooting).

---

## Несколько NPC / анимаций

См. [REFERENCE: Multiple NPCs and animations](./REFERENCE.ru.md#несколько-npc-и-анимаций).

---

## Примеры сценариев

### "NPC inspector idle когда смотришь, dance когда подходишь"

```lua
local ANIMATIONS = {
    idle  = "rbxassetid://IDLE_ID",
    dance = "rbxassetid://DANCE_ID",
}

-- В SmartMotionRunner:
RemoteEvent.OnServerEvent:Connect(function(player, animKey)
    -- ... запустить SmartMotion с ANIMATIONS[animKey]
end)

-- Из клиента по ProximityPrompt:
RemoteEvent:FireServer("dance")
```

### "Climb на блок"

С `LockY = false` в server settings. После Finished — character останется
там где Hips bone закончил визуально. Если нужно точно "на блоке" — можешь
после Finished снапнуть HRP вручную:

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

## Чек-лист "новая анимация готова"

- [ ] AssetId получен и опубликован
- [ ] (Root motion?) KeyframeSequence в Workspace
- [ ] (Root motion?) Bake запущен, Output показал `+N markers`
- [ ] (Root motion?) Сохранил обратно в Roblox, получил новый AssetId
- [ ] `animId` подменён в SmartMotionRunner
- [ ] `animId` подменён в LocalScript
- [ ] Опции `SmartMotion.new` настроены по таблице (Шаг 5)
- [ ] Warmup использует тот же animId (если добавляешь параллельную анимацию,
      добавь второй warmup)
- [ ] F5 → ждёшь warmup → E → визуально работает с первого раза
