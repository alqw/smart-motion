# SmartMotion Baker — установка плагина

🌐 [English](INSTALL.md) · **Русский**

Плагин это **локальный файл** в папке плагинов Studio, не часть проекта.

## Установка

### 1. Открыть папку плагинов

В Studio: **File → Advanced → Open Plugins Folder**.

Обычно это `%LOCALAPPDATA%\Roblox\Plugins\` на Windows.

### 2. Создать `Script` с кодом плагина

1. В Studio открой любой пустой baseplate.
2. В Explorer вставь `Script` в `ServerStorage` (временно).
3. Открой Script, удали всё содержимое.
4. Вставь код из [SmartMotionBaker.server.luau](./SmartMotionBaker.server.luau).
5. **ПКМ по Script → "Save as Local Plugin…"**
6. Имя файла: `SmartMotionBaker.rbxm`. Сохрани в открывшуюся папку плагинов.
7. Удали временный Script из ServerStorage — плагин уже установлен.

### 3. Перезапустить Studio

В тулбаре сверху появится **SmartMotion** с кнопкой **SmartMotion Baker**.

## Использование

См. [WORKFLOW.ru.md](../docs/WORKFLOW.ru.md#шаг-3-запечь-маркеры-только-если-нужен-hrp-motion).

## Опции плагина

| Опция | Что | По умолчанию |
|---|---|---|
| **Target bone** | Откуда брать root motion | пусто (auto: `mixamorig:Hips`) |
| **Resample Hz** | Плотность маркеров | `0` (только оригинальные keyframes) |
| **Zero first frame** | Первый кадр = (0,0,0) | ✓ |
| **Close loop** | Подгоняет последний кадр к первому | ✗ (включай для looping) |
| **Strip old markers** | Чистит предыдущие SM маркеры | ✓ |

> Опции `LockY`, `Power`, `YOffset` — **runtime settings** (в коде, не в
> плагине). Меняй без ре-бейка. См. [REFERENCE.ru.md#settings](../docs/REFERENCE.ru.md#settings).

## Обновление плагина

1. Открой `SmartMotionBaker.rbxm` напрямую в Studio (двойной клик в проводнике
   → откроется в новой вкладке Studio).
2. Замени содержимое Script на новую версию.
3. **Ctrl+S** → плагин автоматически переподгрузится.
4. Иногда требуется **Plugins → Manage Plugins → Disable/Enable** или
   перезапуск Studio.

## Удаление

Удали `SmartMotionBaker.rbxm` из папки плагинов. Перезапусти Studio.

## Где исходник плагина

Последняя версия: [SmartMotionBaker.server.luau](./SmartMotionBaker.server.luau) в этой папке.
