--!nonstrict
-- Все настройки механик в одном месте. Меняй числа тут — и сервер, и клиент подхватят.
-- Единицы: расстояния в студах (1 студ ~ 1 фут), время в секундах.

local Config = {}

-- Персонаж (невидимый «физический» корень). Видимое тело рисуется на клиенте (см. Rig.lua).
Config.Character = {
	RootSize = Vector3.new(1.6, 2, 1.2),
	HipHeight = 1.6,
	-- от центра корня до пола: HipHeight + RootSize.Y/2
	GroundOffset = 2.6,
}

-- Передвижение в стойке
Config.Move = {
	StanceSpeed = 9, -- макс. скорость в стойке
	BackSpeed = 7.5, -- назад медленнее
	Accel = 38, -- разгон (студ/с²)
	Decel = 46, -- торможение
	TurnRate = 10, -- скорость доворота к сопернику (чем больше, тем резче)
	MinSeparation = 3.6, -- ближе этого корпуса не сходятся в нейтрали (нет «проникания»)
	TieSeparation = 3.1, -- в захвате шеи можно стоять ближе
	LockOnRange = 30, -- дальше — нет автодоворота к сопернику
}

-- Ковёр (школьный ковёр фолкстайла): круг 28 футов, центральный круг 10 футов
Config.Mat = {
	Size = 42,
	CircleDiameter = 28,
	CenterCircle = 10,
	OutOfBoundsGrace = 1.0, -- насколько можно заступить за круг корнем
	StartLineOffset = 2.0, -- расстояние от центра до точки старта каждого борца
	Thickness = 0.4,
}

-- Борьба в руках (handfighting) и «преимущество» (кто контролирует руки)
Config.Hands = {
	TieRange = 4.8, -- дистанция, с которой можно дотянуться до шеи
	ReachTime = 0.24, -- время вытягивания руки до захвата
	ParryFrom = 0.04, -- окно отбива чужого захвата (от начала его захвата)
	ParryTo = 0.24,
	SnapTime = 0.26, -- время подготовки «снэпа» (рывок за шею вниз)
	SnappedTime = 0.75, -- сколько соперник «сломан» после снэпа
	ClearTime = 0.28, -- снять чужой захват шеи
	StunTime = 0.4, -- если твой захват отбили
	AdvantageDecay = 9, -- в секунду к нулю
	AdvReach = 14,
	AdvParry = 18,
	AdvSnap = 26,
	AdvClear = 12,
	AdvTieHoldPerSec = 6, -- держишь шею — копишь преимущество
	TieBreakDistance = 5.2,
	-- насколько преимущество (0..100) ускоряет проходы и сужает окна защиты соперника
	WindupBonusAtMax = 0.25,
	DefenseWindowPenaltyAtMax = 0.3,
	SnappedDefensePenalty = 0.55,
}

-- Компенсация пинга: насколько далеко в прошлое сервер верит отметке времени нажатия
Config.Net = {
	MaxLagComp = 0.16,
	ResolveGrace = 0.12, -- ждём поздние пакеты защиты после момента контакта
	BusyTolerance = 0.12,
}

Config.Scoring = {
	Takedown = 3,
	ResetDelay = 1.6, -- пауза после тейкдауна до разведения в центр
}

-- Камера
Config.Camera = {
	ThirdDistance = 7.0,
	ThirdHeight = 4.0,
	ShoulderOffset = 2.6, -- смещение вправо (через плечо), чтобы соперник не прятался за тобой
	FocusTowardOpponent = 0.5, -- куда смотрим: 0 = на себя, 1 = на соперника
	Stiffness = 9, -- «пружина» позиции
	LookStiffness = 12,
	BaseFov = 70,
	FirstPersonFov = 82,
	ShotFovKick = 9,
	MaxManualYaw = math.rad(70),
	ManualReturnSpeed = 2.2,
	CinematicDistance = 12,
}

-- Помощь новичку: подсветка начала прохода соперника кольцом на ковре
Config.ShowTelegraph = true

Config.Colors = {
	Skin = { Color3.fromRGB(234, 192, 160), Color3.fromRGB(198, 145, 105), Color3.fromRGB(141, 95, 66), Color3.fromRGB(92, 62, 45) },
	SingletA = Color3.fromRGB(150, 22, 36), -- бордовый
	SingletB = Color3.fromRGB(24, 52, 120), -- синий
	TrimA = Color3.fromRGB(240, 240, 240),
	TrimB = Color3.fromRGB(250, 200, 40),
	AnkleA = Color3.fromRGB(220, 30, 30), -- в фолкстайле: красная лента
	AnkleB = Color3.fromRGB(30, 170, 60), -- зелёная лента
	Shoe = Color3.fromRGB(25, 25, 28),
	Headgear = Color3.fromRGB(20, 20, 22),
}

return Config
