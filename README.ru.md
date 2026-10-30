# SmartMotion 0.2.0 (локальная версия)

**Новое в 0.2.0:** независимые AnimationTrack для каждого проигрывателя, JointMask, LayerWeight, локальный MotionData вместо обязательного чтения KeyframeSequence из облака, Mode Both, общая запись BoneDrive-слоёв по приоритету и корректные Pause/Stop/Destroy. Остановка слоя освобождает его кости, сохраняя другие слои. FadeOut поддерживает мягкое освобождение. Корневым движением одновременно управляет один слой. SmartMotion.Baker.Prepare создаёт производную последовательность и данные без изменения исходника.

Сборка локальной библиотеки: `rojo build default.project.json -o dist/SmartMotion.rbxmx`. Версия 0.2.0 пока не публиковалась в Wally: используйте локальные исходники или собранную библиотеку. Уже подключённый пакет 0.1.0 сам не обновляется.

Для каталога Character Workshop задайте Mode (InPlace, RootMotion, BoneDrive, Both), MotionData из sidecar JSON, JointMask из joint_mask, Priority через Enum.AnimationPriority и Loop по записи клипа. Both подходит для локального preview/viewmodel; для сетевого NPC разделяйте серверный root motion и клиентский BoneDrive. Игровой контроллер автоматически не устанавливается.


🌐 [English](README.md) · **Русский**

Root motion + bone-driven animation system для Roblox. Решает проблему
скинд-меш ригов (Mixamo и подобных), где стандартный Animator не двигает кости,
плюс даёт честный root motion без двойного счёта.

> **TL;DR**: позволяет анимациям визуально работать как в Animation Editor preview
> (включая сальто, стойки на руках, body twists) И при этом физически двигать
> персонажа по миру (как root motion в Unity / Unreal). Коллизия следует за телом.

---

## Установка

Через [Wally](https://wally.run) — добавь в `wally.toml` своего проекта:

```toml
[dependencies]
SmartMotion = "alqw/smartmotion@0.1.0"
```

```sh
wally install
```

Пакет окажется в `ReplicatedStorage.Packages.SmartMotion`:

```lua
local SmartMotion = require(ReplicatedStorage.Packages.SmartMotion)
```

Полный гайд по интеграции в реальную игру (server + client + RemoteEvent) —
**[docs/TUTORIAL.ru.md](docs/TUTORIAL.ru.md)**.

---

## Зачем это нужно

### Проблема 1: Стандартный Animator + скинд-меш = тело не анимируется

При импорте Mixamo character как skinned mesh:
- `HumanoidRootPart` = `MeshPart` (всё тело — один skinned mesh)
- Иерархия `Bone` инстансов внутри MeshPart

Когда `Animator:LoadAnimation(anim):Play()`:
- ✓ Track запускается, `IsPlaying = true`
- ✗ `Bone.Transform` **остаётся identity** — animator не записывает в bones
- ✗ `Track.TimePosition` **остаётся 0**
- ✗ Тело визуально не двигается

**SmartMotion обходит**: `BoneDrive` mode читает pose data из `KeyframeSequence`
сам и каждый кадр устанавливает `Bone.Transform` вручную.

### Проблема 2: Root motion в Roblox из коробки нет

Анимации Roblox это "in-place" — двигают кости относительно HRP, но сам HRP
не двигается. Чтобы character физически перемещался — нужен отдельный механизм.

**SmartMotion обходит**: `RootMotion` mode запекает позиционные смещения
`mixamorig:Hips` в маркеры (`Keyframe` с именами `SM;x,y,z,...`), и runtime
каждый кадр выставляет `HRP.CFrame` согласно интерполированному маркеру.

### Проблема 3: Двойной счёт при комбинации BoneDrive + RootMotion

Если оба активны одновременно:
- BoneDrive: Hips bone Transform = pose (lift +5.6 Y)
- RootMotion: HRP CFrame += pose (lift +5.6 Y)
- Визуально Hips world = HRP + bone = **+11.2 Y (DOUBLE)**

**SmartMotion обходит**: `RootBone` setting в BoneDrive — для указанной кости
применяется **только rotation** (translation handled by HRP RootMotion).
Default `"mixamorig:Hips"` для Mixamo.

### Проблема 4: Bone.Transform не реплицируется server→client

Если запустить BoneDrive на сервере — клиенты видят T-pose.

**SmartMotion обходит**: BoneDrive **обязан** запускаться в LocalScript.
HRP motion наоборот — на сервере (CFrame реплицируется server→client).

### Проблема 5: HRP.CFrame не реплицируется client→server для NPC

Если двигать HRP NPC из клиента — сервер не примет (server-owned).

**SmartMotion обходит**: с `AnchorRoot = true` сервер анкорит HRP, что
bypass'ит network ownership — все клиенты получают CFrame обновления.

---

## Архитектура

```
┌──────────────────────────────────┐                      ┌──────────────────────────────────┐
│  CLIENT                          │                      │  SERVER                          │
│  StarterPlayerScripts.LocalScript│                      │  ServerScriptService.            │
│                                  │                      │  SmartMotionRunner               │
│  • Ловит ввод (E)                │   RemoteEvent        │                                  │
│  • Шлёт сигнал серверу           │ ──FireServer(mode)─> │  • Принимает сигнал              │
│                                  │                      │  • Запускает HRP root motion     │
│                                  │ <─FireAllClients()── │  • Шлёт "start"/"stop" клиентам  │
│  • На "start": BoneDrive         │                      │                                  │
│    запускает кости локально      │                      │  Mode = "RootMotion"             │
│    Skipping Hips translation     │                      │  AnchorRoot = true               │
│    (keeps Hips rotation)         │                      │  RotationMode = "None"           │
│                                  │                      │                                  │
│  Mode = "BoneDrive"              │                      │                                  │
│  RootBone = "mixamorig:Hips"     │                      │                                  │
└──────────────────────────────────┘                      └──────────────────────────────────┘
        │                                                          │
        │  Bone.Transform                                          │  HumanoidRootPart.CFrame
        │  (локально, не реплицируется)                            │  (реплицируется server→client)
        ▼                                                          ▼
   ┌─────────────────────────────────────────────────────────────────┐
   │                       observer (NPC Model)                      │
   │                                                                 │
   │   HumanoidRootPart [MeshPart] ←── server двигает CFrame         │
   │      └─ mixamorig:Hips [Bone] ←── client держит at identity     │
   │                                    translation (но крутит rot)  │
   │            └─ mixamorig:Spine [Bone]                            │
   │                  └─ ... 54 костей ←── каждый клиент крутит      │
   │                                       Bone.Transform у себя     │
   └─────────────────────────────────────────────────────────────────┘
```

### Почему такой split

Математически эквивалентны два подхода:

| Подход | Bones | HRP | Visual | Collision |
|---|---|---|---|---|
| A (used) | rotation only at root | translates per bake | identical to Anim Editor | follows body |
| B | full pose | static | identical to Anim Editor | stays at start |

Оба дают тот же визуал (доказывается компонентным разложением CFrame). Подход A
выбран потому что **коллизия HRP следует за телом** — важно для прыжков,
лазания, чтобы capsule оказалась там же где body визуально.

---

## Файлы

Структура репозитория:

| Путь в репо | Назначение |
|---|---|
| `src/init.luau` | ModuleScript `SmartMotion` — public API (façade) |
| `src/Player.luau` | Motion loops: RootMotion + BoneDrive |
| `src/RigAdapter.luau` | Абстракция над ригами (R15 / R6 / Mixamo / custom) |
| `src/MarkerCodec.luau` | Encode/decode маркеров root motion |
| `examples/server/SmartMotionRunner.server.luau` | Пример: server HRP motion + warmup |
| `examples/client/SmartMotionController.client.luau` | Пример: client BoneDrive + ввод + warmup |
| `plugin/SmartMotionBaker.server.luau` | Studio-плагин: бейкер маркеров |
| `install-plugin.luau` | Установка локального плагина через `lune run install-plugin` |
| `plugin.project.json` | Rojo-проект для сборки файла плагина |
| `docs/` | [TUTORIAL](docs/TUTORIAL.ru.md) · [WORKFLOW](docs/WORKFLOW.ru.md) · [REFERENCE](docs/REFERENCE.ru.md) · [INDEX](docs/INDEX.ru.md) |

В рантайме (после `wally install` + Rojo):

| Инстанс | Класс | Назначение |
|---|---|---|
| `ReplicatedStorage.Packages.SmartMotion` | ModuleScript | Public API (shared) |
| `ReplicatedStorage.SmartMotionToggle` | RemoteEvent | Client↔Server сигнал |
| `ServerScriptService.*` | Script | Server HRP motion (translation) |
| `StarterPlayer.StarterPlayerScripts.*` | LocalScript | Client BoneDrive (визуал) + ввод |
| `%LOCALAPPDATA%\Roblox\Plugins\SmartMotionBaker.rbxmx` | LocalPlugin | Бейкер маркеров |

---

## Quick start

1. Подключи пакет (Wally) + скрипты из [examples/](examples/) в плейс со скинд-меш NPC `observer` (подробно — [docs/TUTORIAL.ru.md](docs/TUTORIAL.ru.md)).
2. F5 (Play Solo).
3. В Output должно появиться:
   ```
   [Server] SmartMotion warmup complete
   [Client] SmartMotion warmup complete (hidden)
   [Server] SmartMotionRunner ready. E = full root motion, Q = in-place only
   ```
4. Character стоит в T-pose (warmup произошёл невидимо).
5. **E** → full root motion: HRP едет, body анимируется, всё точно как в Animation Editor.
6. **Q** → in-place: HRP стоит, body танцует на месте.

---

## Следующее

- [Подключить в свою игру](docs/TUTORIAL.ru.md) — установка через Wally + server/client/RemoteEvent
- [Добавить новую анимацию](docs/WORKFLOW.ru.md) — полный шаг-за-шагом гайд
- [API reference + опции](docs/REFERENCE.ru.md) — все settings, методы, форматы
- [Troubleshooting](docs/REFERENCE.ru.md#troubleshooting) — типичные баги
- [Установка плагина](plugin/INSTALL.ru.md) — Studio Local Plugin одной командой
- [Вся документация](docs/INDEX.ru.md)

Локальная версия 0.2.2: валидируемые MotionData, общий MotionSampling для runtime/тестера, масштаб Model и bind basis физического корня; сохранена совместимость с прежними невёрсионированными данными. Изменения не опубликованы в Wally. Studio 2.8.0 использует библиотеку внутри Animation Test; отчёты washer включают native/sidecar, Both и два клиента.
