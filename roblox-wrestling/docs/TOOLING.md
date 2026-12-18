# Инструменты: что нужно и как поднять

Ревизия от 18.12.2026. Проверялось в облачной сессии Claude Code (Linux-контейнер, без Roblox Studio
и Blender, без подключённого компьютера пользователя). Ничего из списка ниже, кроме Rojo,
в этой сессии не было, поэтому всё со Studio и Blender делается на твоём компьютере.

| Инструмент | Статус в сессии | Где нужен |
|---|---|---|
| Rojo 7.8.0 (CLI) | **есть** (собирает `.rbxlx`, конвертирует ассеты) | ПК: сборка и синхронизация кода |
| Плагин Rojo для Studio | нет (Studio нет) | ПК |
| Roblox Studio MCP | **не подключён** | ПК: агент управляет открытой Studio |
| Blender MCP (BlenderMCP) | **не подключён** | ПК: агент управляет Blender |
| `Roblox/roblox-blender-plugin` | не установлен (Blender нет) | ПК: выгрузка мешей из Blender в Roblox |
| `Cautioned/Blender-Animations-Plugin` (RBXMonkey) | не установлен | ПК: риг из Studio → Blender → анимация обратно |
| `Staticaliza/Staticaliza-Blender-Animation-Tools` | не установлен | ПК: доп. инструменты анимации в Blender |
| Python 3 + `lupa` | есть | офлайн-тесты `tools/test.py` и `tools/bake.py` |

Содержимое сторонних репозиториев в этой сессии не открывалось: доступ к GitHub здесь ограничен
репозиторием проекта. Команды ниже — общепринятые способы установки. Перед установкой сверься
с README каждого репозитория.

## 1. Rojo
```
# менеджер инструментов (версия закреплена в rokit.toml)
rokit install                    # https://github.com/rojo-rbx/rokit
rojo plugin install              # плагин Rojo в Studio
rojo build default.project.json -o FolkstyleWrestling.rbxlx   # полная сборка места
rojo serve serve.project.json    # живая синхронизация ТОЛЬКО кода (мир/риги в Studio не трогает)
```

## 2. Roblox Studio MCP
Официальный сервер Roblox: https://github.com/Roblox/studio-rust-mcp-server
1. Скачай релиз под свою ОС и запусти установщик. Он ставит плагин в Studio и прописывает сервер
   в Claude Desktop или Cursor.
2. Для Claude Code (в папке проекта):
   ```
   claude mcp add --transport stdio roblox-studio -- "<путь>/rbx-studio-mcp" --stdio
   ```
3. Открой Studio с этим местом: в панели плагинов MCP должен показать, что он подключён.
   После этого `claude mcp list` покажет сервер.

## 3. Blender MCP
В задаче указан `ahujasid/mcp-for-blender`. Известный проект этого автора называется
**`ahujasid/blender-mcp`** (https://github.com/ahujasid/blender-mcp); проверь, какой из них тебе нужен.
1. Установи `uv` (https://docs.astral.sh/uv/).
2. В Blender: Edit → Preferences → Add-ons → Install… → `addon.py` из репозитория → включи «Blender MCP».
3. В Blender: N-панель → вкладка BlenderMCP → **Connect**.
4. Для Claude Code:
   ```
   claude mcp add blender -- uvx blender-mcp
   ```

## 4. Аддоны Blender для Roblox
* **Roblox/roblox-blender-plugin** (https://github.com/Roblox/roblox-blender-plugin) — выгрузка мешей
  из Blender прямо в Roblox (вход через аккаунт). Ставится как аддон: Add-ons → Install… → zip релиза.
* **Cautioned/Blender-Animations-Plugin (RBXMonkey)** (https://github.com/Cautioned/Blender-Animations-Plugin) —
  пара «плагин Studio + аддон Blender»: экспорт рига из Studio в Blender, анимация, импорт обратно в Studio.
  Работает с любым Motor6D-ригом — наш `ReplicatedStorage/Rigs/Wrestler` подходит
  (имена R15, Motor6D в дочерних частях).
* **Staticaliza/Staticaliza-Blender-Animation-Tools** (https://github.com/Staticaliza/Staticaliza-Blender-Animation-Tools) —
  инструменты анимации для Blender; установка по README репозитория.

## Путь анимации «Blender → игра»
1. Studio: выдели `ReplicatedStorage/Rigs/Wrestler` → плагин RBXMonkey → экспорт рига.
2. Blender: импорт рига аддоном, анимируй слот (Stance, HandFight, HighCrotch, SingleLeg, DoubleLeg,
   Sprawl, Downblock — см. DESIGN.md → «Анимации»).
3. Импорт анимации обратно в Studio → сохрани в Roblox (Animation Editor → Publish) → получишь `rbxassetid://…`.
4. Впиши id в `default.project.json` → `ReplicatedStorage.Animations.<Слот>.$properties.AnimationId`
   (и/или прямо в Studio в объект Animation) → пересобери место.
