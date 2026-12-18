# Folkstyle Wrestling (Roblox) — правила для ИИ-агентов и разработчиков

Игра: школьная борьба (US high school folkstyle), 1 на 1 онлайн, телефон и ПК.
Перед работой прочитай `DESIGN.md` (как всё должно выглядеть и устроено) и `docs/TOOLING.md`
(какие инструменты нужны и как их поднять).

## Где что лежит
| Путь | Что это | Источник правды |
|---|---|---|
| `src/shared`, `src/server`, `src/client` | код (Luau) | файлы в репо |
| `assets/world/*.rbxmx` | лобби и залы → `Workspace/World/*` | **сами .rbxmx** (правятся в Studio) |
| `assets/rigs/*.rbxmx` | R15-риги борца и судьи, FX → `ReplicatedStorage/Rigs`, `StarterPlayer/StarterCharacter` | сами .rbxmx |
| `default.project.json` | полная сборка места: код + ассеты + Lighting + слоты анимаций + Remotes | файл |
| `serve.project.json` | живая синхронизация **только кода** (`rojo serve serve.project.json`) | файл |
| `tools/bake.py` + `tools/bake/*.lua` | генераторы начального мира и ригов (инструмент разработки, не игра) | — |
| `tools/test.py` | офлайн-проверки без Studio | — |
| `.mcp.json` | MCP-серверы Roblox Studio и Blender для Claude Code на Windows (см. `docs/TOOLING.md`) | файл |

## Жёсткие правила
1. **Никакой генерации сцены в рантайме.** Статичная геометрия (пол, стены, трибуны, ковры, табло,
   свет зала) живёт в `assets/world`. Код может только *найти* готовое (`server/World.lua`),
   клонировать шаблон (`Rigs`, `FX`) и строить интерфейс (ScreenGui). `Instance.new("Part")` в `src/` —
   только для временных эффектов, и лучше через шаблон из `ReplicatedStorage/FX`.
2. **Персонажи — только R15-риги** с Humanoid, Animator и Motor6D (имена частей и суставов R15,
   Motor6D лежит в дочерней части). Части тела: `Massless = true`, `CanCollide = false`,
   `CollisionGroup = "Wrestler"`; сталкивается только `HumanoidRootPart`. Не собирать тела из Part в скриптах.
3. **Позы ставятся через `Motor6D.Transform`** (`shared/Body.lua`) или Animator (слоты
   `ReplicatedStorage/Animations`, `shared/AnimSlots.lua`). Не двигать части тела через CFrame/BulkMoveTo.
4. **Один слой ввода** (`client/Input.lua`): три действия S/A/H для клавиатуры, геймпада и тача.
   Логика игры не знает, с какого устройства пришло нажатие.
5. **Сервер решает всё** (`server/Match.lua` и модули): клиент присылает только нажатия с метками времени.
6. **Свет без кислоты:** никакого `Neon`, `BloomEffect`, `SunRaysEffect`. Только `Future` + SpotLight/PointLight
   в светильниках. Значения — в `DESIGN.md`.
7. **Все числа баланса — в `shared/Config.lua`**, не размазывать константы по коду.
8. **Не выдумывать API Roblox.** Если не уверен в свойстве/методе — проверь документацию
   (create.roblox.com/docs) или скажи, что не проверено. Не писать «готово», если не проверено.
9. **Не перезаписывать то, что правили в Studio.** Если `assets/*.rbxmx` уже правили руками,
   `tools/bake.py` для них не запускать (он перезапишет файлы). Сначала сохрани модель из Studio.

## Как вносить изменения
* Код: `rojo serve serve.project.json` + плагин Rojo в Studio (синхронизируется только код,
  мир и риги в Studio не трогаются).
* Мир/риги: правь в Studio → ПКМ по папке (`Workspace/World/Gym` и т.п.) → **Save to File…** →
  перезапиши `assets/world/Gym.rbxmx` → коммит. Имена-метки менять нельзя (см. DESIGN.md → «Метки»).
* Id своих анимаций: впиши в `default.project.json` → `ReplicatedStorage.Animations.<Слот>.$properties.AnimationId`
  (если вписать только в Studio, следующая сборка из репо их сотрёт).
* Сборка файла места: `rojo build default.project.json -o FolkstyleWrestling.rbxlx`.

## Проверка перед коммитом
```
pip install lupa
python3 tools/test.py          # syntax, server, tut, mp, client, menu, push, stamina, walk — TOTAL ERRORS: 0
rojo build default.project.json -o FolkstyleWrestling.rbxlx
```
Офлайн-тесты не заменяют Studio: физику, рендер, свет и сеть смотри вручную (README → «Что проверить в Studio»).

## Стиль
* Комментарии в коде — по-русски, коротко и по делу; тексты интерфейса — по-английски.
* Без заглушек «TODO: implement», без фейковых данных под видом настоящих, без мёртвого кода.
* Новая зависимость/инструмент — только если без неё никак, и с записью в `docs/TOOLING.md`.
