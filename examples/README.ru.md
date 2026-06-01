# SmartMotion — examples

🌐 [English](README.md) · **Русский**

Рабочая интеграция «сервер + клиент + RemoteEvent», вытащенная из живого плейса.
Это **референс-код**, на котором построен [docs/TUTORIAL.ru.md](../docs/TUTORIAL.ru.md) —
открой туториал, если хочешь пошаговый разбор.

| Файл | Куда положить | Класс |
|---|---|---|
| [server/SmartMotionRunner.server.luau](./server/SmartMotionRunner.server.luau) | `ServerScriptService` | `Script` |
| [client/SmartMotionController.client.luau](./client/SmartMotionController.client.luau) | `StarterPlayer.StarterPlayerScripts` | `LocalScript` |

## Что нужно, чтобы это завелось

1. **Пакет SmartMotion** установлен через Wally → лежит в `ReplicatedStorage.Packages.SmartMotion`
   (см. [../docs/TUTORIAL.ru.md](../docs/TUTORIAL.ru.md#1-установка-через-wally)).
2. **RemoteEvent** с именем `SmartMotionToggle` в `ReplicatedStorage`
   (туториал показывает, как создать в рантайме или в `*.project.json`).
3. **NPC-модель** в `Workspace` с именем из константы `NPC_NAME` (по умолчанию `observer`).
   Это скинд-меш риг (Mixamo) с `HumanoidRootPart` = `MeshPart` и костями внутри.
4. **AnimationId** в константе `animId` — для root motion с **запечёнными SM-маркерами**
   (как запечь — [../docs/WORKFLOW.ru.md](../docs/WORKFLOW.ru.md)).

Оба скрипта в шапке имеют блок `-- ⚙️ CONFIGURE:` — поменяй `NPC_NAME` и `animId` под себя.
Значения **должны совпадать** на сервере и клиенте.

## Управление (как в извлечённом примере)

| Клавиша | Что делает |
|---|---|
| **E** | `full` — bones + HRP физически едет (full root motion) |
| **Q** | `inplace` — только bones, HRP стоит (танец на месте) |

Повторное нажатие — стоп (тоггл).

## Подключить в Rojo (опционально, для теста)

В своём `*.project.json`:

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

Сам пакет монтируется отдельно из `Packages` (его ставит Wally). Подробности —
в [туториале](../docs/TUTORIAL.ru.md).
