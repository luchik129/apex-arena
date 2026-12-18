# Инструменты: что нужно и как поднять (Windows + Claude Code)

Обновлено 18.12.2026. Studio и Blender работают на твоём ПК, а облачная сессия Claude к ним не
подключается (у неё нет доступа к твоему `localhost`). Поэтому MCP настраивается и запускается
локально: открываешь Claude Code в папке `roblox-wrestling` на своём компьютере.

## Что проверено
| Что | Результат |
|---|---|
| `mcp-for-blender` на PyPI | есть, 2.6.7, автор ahujasid. Старое имя `blender-mcp` теперь ставит его же |
| `uvx mcp-for-blender install-addon` | команда есть в пакете (также `setup`, `addon-paths`, `update`) |
| Roblox Studio MCP | команда твоя (`%LOCALAPPDATA%\Roblox\mcp.bat` — его кладёт сама Studio); из облака не проверить |
| Rojo | 7.8.0, закреплён в `rokit.toml`; `default.project.json` собирает всё место |
| `.mcp.json` в этой папке | оба сервера прописаны для Claude Code (уровень проекта) |

## 1. Проверить, что стоит на ПК (PowerShell)
```
uv --version; node --version; npx --version; git --version
claude mcp list
```
Нет `uv` → `winget install --id=astral-sh.uv -e` (или https://docs.astral.sh/uv/), потом перезапусти терминал.

## 2. MCP-серверы для Claude Code
Вариант А — уже готово: `roblox-wrestling/.mcp.json` (уровень проекта). Запусти `claude` в этой папке;
при первом старте Claude Code спросит, доверять ли серверам из `.mcp.json` → разреши.

Вариант Б — для всех проектов (уровень пользователя), командами:
```
claude mcp add --scope user --transport stdio Roblox_Studio -- cmd.exe /c "cd /d %LOCALAPPDATA%\Roblox && .\mcp.bat"
claude mcp add --scope user --transport stdio blender -- uvx mcp-for-blender
```
(Если сервер с таким именем уже есть, сначала `claude mcp remove <имя>`.)

Для Claude Desktop (`%APPDATA%\Claude\claude_desktop_config.json`) — те же записи в `"mcpServers"`, что в `.mcp.json`.
У `mcp-for-blender` есть и автонастройка: `uvx mcp-for-blender setup`. Она дописывает конфиги
Claude Code / Claude Desktop / Cursor (старый файл сохраняет в `.bak`), ставит аддон и включает его,
если Blender закрыт.

## 3. Что нажать руками
**Blender**
1. Закрой Blender → `uvx mcp-for-blender install-addon` (поставит аддон в папку самой новой версии Blender
   и, если Blender закрыт, включит его).
2. Открой Blender → Edit → Preferences → Add-ons → найди «MCP for Blender» → галочка должна стоять.
3. В 3D-окне: N-панель → вкладка BlenderMCP → **Start MCP Server**.
4. В пакете есть телеметрия. Как отключить — смотри README пакета
   (в коде есть переменные `BLENDER_MCP_DISABLE_TELEMETRY` / `DISABLE_TELEMETRY`).

**Roblox Studio**
1. Открой `FolkstyleWrestling.rbxlx` в Studio (Studio должна быть запущена — без неё `mcp.bat` не к чему подключиться).
2. Включи в Studio MCP-сервер (в последних версиях — в настройках Assistant / MCP; точное название
   пункта зависит от версии Studio).
3. Проверь, что файл есть: `dir %LOCALAPPDATA%\Roblox\mcp.bat`.

**Проверка:** `claude mcp list` → `Roblox_Studio` и `blender` должны быть ✓ Connected.

## 4. Rojo
```
rokit install                    # https://github.com/rojo-rbx/rokit (версия из rokit.toml)
rojo plugin install              # плагин в Studio
rojo build default.project.json -o FolkstyleWrestling.rbxlx   # полная сборка места
rojo serve serve.project.json    # живая синхронизация ТОЛЬКО кода
```

## 5. Перенести v0.6 в свой плейс
Всё уже лежит объектами в `FolkstyleWrestling.rbxlx`: `Workspace/World` (залы и свет ламп),
`Lighting` (+ Atmosphere, Sky, GymGrade), `ReplicatedStorage/Rigs` (R15 с Animator),
`StarterPlayer/StarterCharacter`, `ReplicatedStorage/Animations` (слоты), код.
* **Проще всего:** открой этот файл в Studio → File → Publish to Roblox (в новый или в свой опыт).
* **В уже открытый свой плейс:** `rojo serve default.project.json` → в Studio плагин Rojo → **Connect** → дождись
  синхронизации → **Disconnect** → File → Save. Rojo заменит код, мир, риги и свет на версию из репо.
  Если в плейсе есть свои правки в этих папках, сохрани их сначала (Save to File).
* После подключения Studio MCP локальный Claude Code может проверить сцену прямо в Studio
  (что `Workspace/World/*`, `Lighting` и `StarterCharacter` на месте).

## 6. Анимационный аддон: какой основной
**Основной — RBXMonkey (`Cautioned/Blender-Animations-Plugin`).** Это полный цикл:
плагин Studio экспортирует любой Motor6D-риг (наш `Rigs/Wrestler` подходит), в Blender анимируешь,
обратно импортируешь в Studio. Как раз под слоты `ReplicatedStorage/Animations`.
Staticaliza держи как дополнительные инструменты, только если понадобится что-то, чего нет в RBXMonkey.
Совместимость с твоими версиями Blender/Studio я не проверял (репозитории аддонов из этой сессии недоступны).
Смотри поддерживаемую версию Blender в последнем релизе RBXMonkey; если она ниже твоей — поставь ту, что указана.

### Путь анимации «Blender → игра»
1. Studio: выдели `ReplicatedStorage/Rigs/Wrestler` → плагин RBXMonkey → экспорт рига.
2. Blender: импорт рига аддоном → анимируй слот (Stance, HandFight, HighCrotch, SingleLeg, DoubleLeg,
   Sprawl, Downblock — DESIGN.md → «Анимации») → экспорт.
3. Studio: импорт → Animation Editor → Publish → `rbxassetid://…`.
4. Id впиши в `default.project.json` → `ReplicatedStorage.Animations.<Слот>.$properties.AnimationId`
   (и/или в объект Animation в Studio).

## Остальное
* `Roblox/roblox-blender-plugin` — выгрузка мешей из Blender в Roblox (аддон Blender, zip из релиза).
  Пригодится, когда будешь заменять блоки тела мешами.
* Python 3 + `pip install lupa` — для `tools/test.py` и `tools/bake.py`.

## Веб-эмулятор (`tools/emu`) — проверка с телефона без ПК
Тот же код игры (`src/`) крутится в браузере поверх офлайн-моков `tools/lua`: Lua 5.4 в WebAssembly
(**wasmoon 1.16.0**), картинка — **three.js 0.160.0**, интерфейс игры (ScreenGui) рисуется на canvas.
Режимы: лобби (ходьба, бег, прыжок) и матч с ботом (EASY / MEDIUM / HARD). Не Roblox: свет, физика
(ровный пол) и звук упрощены, сети нет — финальная проверка всё равно в Studio.
```
npm i wasmoon@1.16.0 three@0.160.0           # в любой временной папке
python3 tools/emu/build.py out/ node_modules  # собрать
cd out && python3 -m http.server              # открыть http://localhost:8000
```
