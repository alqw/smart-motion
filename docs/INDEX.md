# SmartMotion Documentation

Полная документация системы SmartMotion для root motion + bone-driven анимаций
в Roblox.

## Файлы

| Файл | Что внутри |
|---|---|
| [../README.md](../README.md) | Обзор системы, зачем нужна, архитектура, quick start |
| [TUTORIAL.md](./TUTORIAL.md) | **Как использовать в реальной игре** (server + client + RemoteEvent), от установки через Wally до триггеров |
| [WORKFLOW.md](./WORKFLOW.md) | Пошаговый гайд: добавить новую анимацию от FBX до работающего NPC |
| [REFERENCE.md](./REFERENCE.md) | API reference: все опции, методы, форматы данных, troubleshooting, математика |
| [../plugin/INSTALL.md](../plugin/INSTALL.md) | Установка плагина SmartMotion Baker в Studio |
| [../plugin/SmartMotionBaker.server.luau](../plugin/SmartMotionBaker.server.luau) | Исходник плагина (последняя версия) |
| [../examples/](../examples/) | Готовые server/client скрипты, на которых построен TUTORIAL |

## С чего начать

1. **Никогда не работал с этим?** → [../README.md](../README.md) для понимания зачем
2. **Хочу подключить в свою игру?** → [TUTORIAL.md](./TUTORIAL.md)
3. **Хочу добавить анимацию?** → [WORKFLOW.md](./WORKFLOW.md)
4. **Что-то не работает?** → [REFERENCE.md#troubleshooting](./REFERENCE.md#troubleshooting)
5. **Какие опции есть?** → [REFERENCE.md#settings](./REFERENCE.md#settings)
6. **Установить плагин?** → [../plugin/INSTALL.md](../plugin/INSTALL.md)

## Главное запомнить

| Что | Где |
|---|---|
| HRP motion (translation) | Server-side ([examples/server/SmartMotionRunner.server.luau](../examples/server/SmartMotionRunner.server.luau)) |
| Bone animation (визуал) | Client-side ([examples/client/SmartMotionController.client.luau](../examples/client/SmartMotionController.client.luau)) |
| Маркеры root motion | Запекаются плагином в `KeyframeSequence` |
| Pose data для bones | Читается runtime'ом напрямую (не требует бейка) |
| **Предотвращение double-count** | Client BoneDrive: `RootBone = "mixamorig:Hips"` |
| **Гладкость первого Play** | Invisible warmup на server + client при init |

## Минимальный setup (Mixamo character)

```lua
-- Server (двигает HRP физически):
SmartMotion.new(npc, animId, {
    Mode = "RootMotion",
    RotationMode = "None",
    LockY = true,
    AnchorRoot = true,
    DisableMovement = true,
}):Play()

-- Client (двигает кости визуально):
SmartMotion.new(npc, animId, {
    Mode = "BoneDrive",
    RootBone = "mixamorig:Hips",  -- ВАЖНО: skip Hips translation
}):Play()
```

`RootBone = "mixamorig:Hips"` критично — это говорит BoneDrive **не** применять
translation у Hips bone (HRP RootMotion handles это). Без этого получишь
double-counting и character будет двигаться в 2 раза дальше визуально.

## Архитектура одним диаграммой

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
