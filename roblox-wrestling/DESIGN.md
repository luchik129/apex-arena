# DESIGN — как игра выглядит и как устроены мир и персонажи

## Направление
Настоящая американская школьная борьба: спортзал, винил ковра, деревянные трибуны, маты на стенах,
лампы под потолком. Спокойно и читаемо: матовые материалы, мягкий свет сверху, никаких
светящихся поверхностей, кислотных цветов и пересвета. Персонажи — простые скруглённые формы
(шар-голова с челюстью, цилиндры рук и ног, шары в суставах): чистый силуэт важнее деталей,
чтобы позы читались с телефона.

## Цвета (`shared/Config.lua → Colors`)
| Роль | Цвет |
|---|---|
| Синглет угла A (красная лента) | 150, 22, 36 — бордовый; лента 220, 30, 30 |
| Синглет угла B (зелёная лента) | 24, 52, 120 — синий; лента 30, 170, 60 |
| Разминочная форма (вне ковра) | 52, 56, 66 |
| Судья | рубашка 196, 196, 192, полоски 52, 52, 56, брюки 28, 28, 32 |
| Кожа | 4 тона в `Colors.Skin` |
| Школы (ковры, флаги) | WOLVES, TIGERS, EAGLES, RAMS, BULLDOGS, HAWKS — `tools/bake/worldgen.lua` |

Материалы: ковёр и разметка — `Rubber`; маты на стенах — `Leather`; пол — `WoodPlanks`;
стены — `Concrete`/`Brick`; трибуны — `Metal` + `WoodPlanks`; тела — `SmoothPlastic`.
**Запрещено:** `Neon`, `ForceField`, `Glass` (кроме витрины кубков).

## Свет
Базовый (`default.project.json → Lighting`; его же видно в режиме редактирования Studio):

| Свойство | Значение | Почему |
|---|---|---|
| Technology | Future | настоящие тени и свет ламп |
| Brightness | 2 | стандарт Roblox; зал закрыт крышей, солнце внутрь почти не попадает |
| ClockTime | 14 | ровный дневной свет неба |
| Ambient | 110, 108, 104 | света, куда не достают лампы: зал не проваливается в черноту |
| OutdoorAmbient | 140, 140, 140 | |
| EnvironmentDiffuseScale | 1 | мягкий рассеянный свет от неба/окружения |
| EnvironmentSpecularScale | 0.25 | лёгкие блики без зеркального винила |
| GlobalShadows / ShadowSoftness | true / 0.25 | |
| ExposureCompensation | 0 | |
| Atmosphere | Density 0.2, Haze 0, Glare 0 | чуть воздуха вдали, без дымки |
| Sky | стандартное небо | |
| GymGrade (ColorCorrection) | Contrast 0.05, Saturation 0, Brightness 0 | |
| Fatigue (ColorCorrection) | выключен; клиент включает при усталости (Saturation до −0.45) | видно, что сил мало |
| Bloom / SunRays / DepthOfField | **нет** | именно они давали «свечение» |

Светильники (в `assets/world`): SpotLight, Brightness 2.0–2.4 (лобби 2.0, зал 2.2, район 2.4),
Range ≤ 60, угол 110–120°; финал штата — 4 прожектора 3.2 на ковёр + 6 PointLight 1.4 над трибунами.
Тени отбрасывают только средние лампы (дешевле для телефона).

В игре клиент плавно подстраивает Lighting под локацию (`shared/Locations.lua → light`):
все локации около базовых значений; финал штата темнее (Ambient 84, 84, 92, Brightness 1.5), но трибуны видно.

## Мир (`assets/world`, `Workspace/World`)
Локации стоят в одном месте на расстоянии 600 studs по X: Lobby (0), WrestlingRoom (600), Gym (1200),
District (1800), StateFinals (2400). Внутри каждой:
```
<Локация>/Structure   Floor, WallNorth/South/West/East, Ceiling, WallPads, Trusses
<Локация>/Stands      BleachersSouth/North: Riser, Seat, Fans/Fan(Body, Head)
<Локация>/Lights      HighBay(Housing, Diffuser+SpotLight) | LightPanel | Spotlight | HouseLight
<Локация>/Decor       Banner, Flags, CenterHungBoard, Lockers, Benches, TrophyCase, FloorLogo
Lobby/Decor/Extras    WallPads, Doors (EXIT, LOCKER ROOM), WarmUp (ковёр, манекены, маты, канат),
                      Bleachers (ступени, можно залезть), WeighIn (весы), Banner (чемпионы), Guides
<Локация>/Mats        Mat1..N: Base, Lines, Logo, ScoreTable
<Локация>/Markers     SpectatorPoint (залы) | LobbySpawn (лобби)
Lobby/Pads            Pad_ranked | Pad_bot | Pad_tutorial: Base, Ring, Inner, PadTouch, Sign, SubSign
Lobby/Boards          Board_rating | _wins | _pins | _server | _live: Panel → SurfaceGui Screen → List → Row1..10
```
Коллизии: пол, стены, трибуны, мебель — `CanCollide`; декор, линии, люди на трибунах, светильники,
невидимые метки — `CanCollide = false`, `CanQuery = false`, `CanTouch = false`. Всё `Anchored`.

### Метки (на них завязан код — не переименовывать)
| Что | Где | Что читает код |
|---|---|---|
| Ковёр | `Mats/*` — Model с атрибутом `MatIndex` | верх детали `Base` (PrimaryPart) = центр ковра |
| Трибуна для зрителей | `Markers/SpectatorPoint` | CFrame |
| Точка появления | `Lobby/Markers/LobbySpawn` (SpawnLocation) | CFrame (смотрит на площадки) |
| Площадка режима | часть с атрибутом `Pad` = ranked / bot / tutorial | Touched |
| Табло | часть с атрибутом `Board` = rating / wins / pins / server / live | её SurfaceGui → `List/Row1..10` |
| Локация | папка `Workspace/World/<folder>` из `Locations.lua` | имя папки |

Свой зал из Creator Store: замени содержимое `Structure`, `Stands`, `Lights`, `Decor` нужной локации,
метки и ковры оставь (или перенеси с теми же именами и атрибутами).

## Персонажи (`assets/rigs`)
R15-риг: `HumanoidRootPart` + 15 частей с именами R15 + детали, Humanoid (`RigType = R15`) с `Animator`.

| Часть R15 | Размер (studs) | Сустав (Motor6D в этой части) | Part0 |
|---|---|---|---|
| LowerTorso | 1.5 × 0.75 × 0.9 | Root | HumanoidRootPart |
| UpperTorso | 1.75 × 1.6 × 1.0 | Waist | LowerTorso |
| Head | шар 1.12 | Neck | UpperTorso |
| Left/RightUpperArm | 0.52 × 1.1 × 0.52 | Left/RightShoulder | UpperTorso |
| Left/RightLowerArm | 0.46 × 1.0 × 0.46 | Left/RightElbow | UpperArm |
| Left/RightHand | шар 0.46 (кулак) | Left/RightWrist | LowerArm |
| Left/RightUpperLeg | 0.66 × 1.35 × 0.66 | Left/RightHip | LowerTorso |
| Left/RightLowerLeg | 0.56 × 1.3 × 0.56 | Left/RightKnee | UpperLeg |
| Left/RightFoot | 0.58 × 0.3 × 1.02 | Left/RightAnkle | LowerLeg |

* Поза покоя — стоя, руки вниз; оси суставов совпадают с осями рига (как у R15), C0/C1 — точка сустава.
* `HumanoidRootPart` 1.6 × 2 × 1.2, `HipHeight` 1.6 (центр корня на 2.6 над полом), `CanTouch = true`
  (нужен для площадок), `RootPriority = 127`.
* **Вид** (`shared/Rig.lua → Rig.Details`, запекает `tools/bake/riggen.lua`): кости рук и ног
  (UpperArm, LowerArm, UpperLeg, LowerLeg) **невидимы** — поверх них приварены `Weld` цилиндры
  (Bicep, Forearm, Thigh, Shin, Short, ShoeTop) и шары в суставах (Delt, Elbow, Knee), поэтому
  на сгибах нет щелей и углов. Голова — шар + челюсть-цилиндр, нос, глаза-шары, шлем (наушники-диски,
  ремень). Шея — цилиндр на корпусе.
* Атрибут `Slot` у детали говорит, каким цветом её красить (Skin, Singlet, Trim, Headgear, Anklet,
  Shoe, Eye; **Sleeve / Pant / Collar** — на ковре цвет кожи, вне ковра — разминочный костюм).
* Мелкие детали (глаза, нос, ремни, лента, локти) — `CastShadow = false`: тени от них не видны,
  а рендер дешевле. Итого 48 частей на борца, из них видно 39.
* Все части тела: `Massless`, `CanCollide = false`, `CollisionGroup = "Wrestler"` (группа не сталкивается сама с собой).
* У борца в шаблоне есть `Head/NameTag` (BillboardGui) и `HumanoidRootPart/ChallengePrompt`; у бота сервер удаляет prompt.

### Походка вне ковра (`client/Visuals.lua → lobbyPose / WalkFeet`)
* В лобби работает стандартное управление Roblox (`Controller:SetLobbyMode`): ходьба
  `Config.Lobby.WalkSpeed`, бег — **Shift** (на геймпаде нажать стик), прыжок, корпус сам
  поворачивается по ходу. На ковре управление снова ведёт Controller.
* Ноги идут по циклу шага: ступня на опоре движется ровно со скоростью тела (не скользит),
  длина шага ограничена длиной ноги, быстрее — чаще шаги; шаг плавно переходит в бег
  (короче опора, фаза полёта, руки согнуты). Таз качается и поворачивается за ногой, плечи —
  навстречу, руки маховые, корпус кренится в поворот, голова смотрит в поворот. Стоя —
  переступания при развороте, дыхание, перенос веса, иногда оглядывается. В прыжке — группировка.
* Разворот: корень Roblox поворачивается рывком, тело доворачивается плавно (`Lobby.TurnSmooth`).
* **Оптимизация:** тела вне ковра дальше `Lobby.LodFar` от камеры анимируются раз в `LodRate`
  кадров, дальше `LodCull` — не пересчитываются вовсе. Борцы на коврах — всегда каждый кадр.

### Свой персонаж из Blender
Можно заменить блоки мешами (MeshPart), если сохранить **имена частей и суставов** и иерархию:
Motor6D внутри дочерней части с правильными Part0/Part1. Пропорции лучше держать близкими к таблице —
процедурные позы (IK рук/ног к сопернику и ковру) считаются под эти длины костей.

## Анимации
Два источника, которые не мешают друг другу:
1. **Процедурные позы** (по умолчанию): `shared/Rig.lua` (IK), `Anims.lua` (клипы), `Stances.lua` (позиции),
   `client/Visuals.lua` смешивает и ставит через `Body.Apply` → `Motor6D.Transform`.
2. **Свои анимации** в слотах `ReplicatedStorage/Animations` (`shared/AnimSlots.lua`):

| Слот | Когда играет | Loop |
|---|---|---|
| Stance | борец на ковре в стойке, без приёма и захвата | да |
| HandFight | в стойке с захватом шеи/запястья, а также Reach/Parry/Snap/Clear | да |
| HighCrotch / SingleLeg / DoubleLeg | проход (один раз на попытку) | нет |
| Sprawl / Downblock | защита (один раз) | нет |

Пустой `AnimationId` = работает процедурная поза. С id телом в этой ситуации управляет Animator
(приоритет Action), после окончания клипа — снова процедурная поза. В позициях (нога, голова, партер,
спина) и в связках тейкдаунов всегда процедурные позы: они зависят от соперника.
Анимации делаются на шаблоне `ReplicatedStorage/Rigs/Wrestler` (экспорт рига в Blender — см. `docs/TOOLING.md`).

## Выносливость и WASD (чувство игры)
* Нажимать много можно — точность просто выгоднее: золото на ползунке = бонус и чуть сил назад,
  промах = зона уже на 2 с. Стамина не должна «кончаться за секунду» и «копиться минуту»: цели —
  полный бак за 6–8 с отдыха, у «мешалки» без сил не больше ~20% времени (`tools/test.py stamina`).
* Усталость видно сразу в трёх местах: полоса внизу (цвет и подпись), края экрана и цвет картинки,
  поза тела (голова и руки ниже) и покачивание камеры.
* WASD всегда что-то значит: в стойке — угол и дистанция, в позициях — давление (`Config.Push`).
* Все числа — в `Config.Stamina` и `Config.Push`.

## Интерфейс
Шрифты Gotham (Black — заголовки, Bold — текст). Тёмные полупрозрачные панели, золотой акцент 226, 186, 80,
красный/зелёный — только для углов. Три кнопки действий под большой палец справа (телефон),
Space/Q/E на клавиатуре, A/X/Y на геймпаде.
