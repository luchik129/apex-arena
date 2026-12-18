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

-- Очки по правилам NFHS (школьный фолкстайл США, сезон 2024-25 и новее)
Config.Scoring = {
	Takedown = 3,
	Escape = 1,
	Reversal = 2,
	-- ниар-фолл: сколько секунд держал спину соперника под критерием -> столько очков (2..4)
	NearFallMin = 2,
	NearFallMax = 4,
	FallSeconds = 2, -- обе лопатки прижаты 2 с = туше (fall), схватка окончена
	TechFall = 15, -- разница 15 очков = техническое преимущество
	Major = 8, -- победа с разницей 8–14 = major decision
	ResetDelay = 1.6, -- пауза после остановки до рестарта
}

-- Регламент схватки
Config.Rules = {
	Periods = 3,
	PeriodLength = 120, -- 3 периода по 2 минуты (школьный стандарт)
	OvertimeLength = 60, -- овертайм «до первого очка»
	ChoiceTimeout = 8, -- сколько ждём выбор позиции во 2-м и 3-м периоде
	StallNoAttempt = 25, -- нейтраль: столько секунд без атак (при активном сопернике) = пассивность
	StallBottom = 18, -- партер: нижний без попыток выйти
	StallTop = 24, -- партер: верхний без попыток перевернуть
	-- NFHS: 1-е — предупреждение, затем 1, 1, 2 очка сопернику, 5-е — дисквалификация
	StallPenalty = { 0, 1, 1, 2 },
	Stalemate = 8, -- клинч без прогресса в позиции — судья разводит
	NextMatchDelay = 7,
}

-- Выносливость: не даёт спамить. Каждое действие тратит, удержания тратят в секунду.
Config.Stamina = {
	Max = 100,
	Regen = 11, -- в нейтрали, когда ничего не делаешь
	RegenDelay = 0.7, -- пауза после действия, потом пойдёт восстановление
	RegenMat = 6, -- в партере/клинче (если ничего не держишь)
	SpamDecay = 1.0, -- «счётчик спама» уменьшается на столько в секунду
	SpamCostMult = 0.35, -- каждое быстрое повторение дороже на 35%
	Gassed = 12, -- ниже — проходы невозможны, всё медленнее
	Cost = {
		SingleLeg = 11, DoubleLeg = 14, HighCrotch = 12, Fake = 4, Switch = 4,
		Sprawl = 9, Downblock = 6, Reach = 3, Snap = 8, Parry = 2, Strip = 4,
		Chain = 7, Whizzer = 6, SpinBehind = 9, ReShot = 10, ClearHead = 5, Release = 0,
		StandUp = 10, SitOut = 8, TurnIn = 7, Switch_ = 12, Granby = 14, HandControl = 5, CutHands = 6,
		Breakdown = 9, HalfNelson = 10, Cradle = 13, MatReturn = 12, Tilt = 11, Cut = 0,
		HipHeist = 9,
	},
	-- удержание (в секунду)
	Hold = {
		Drive = 8, HipsBack = 8, Pressure = 5, HeadUp = 6,
		Ride = 1.6, Base = 1.6, BuildUp = 3, Lock = 4, Post = 4,
		Sink = 6, Bridge = 9, Wrist = 4, SprawlHold = 10, BlockHold = 5,
	},
	-- что тратится у соперника, пока ты держишь (давление)
	Pressure = { Ride = 1.5, Pressure = 3, Sink = 4, Drive = 2, Wrist = 1.5 },
}

-- Позиционные «борьбы» (клинч за ноги, захват головы, партер, удержание на лопатках).
-- Счётчик m: 0..1, чем больше — тем лучше атакующему/верхнему.
Config.Battle = {
	Momentum = 0.35, -- «инерция»: кто ведёт в позиции, тому легче дожать (против вечных клинчей)
	Opening = 0.45, -- |sway| больше этого = момент для приёма (видно по качанию корпуса)
	Leg = { Drive = 0.34, HipsBack = 0.40, Chain = 0.25, ChainMiss = 0.08, Whizzer = 0.25, WhizzerMiss = 0.08,
		PassiveO = 0.08, PassiveD = 0.07 },
	Front = { Pressure = 0.25, HeadUp = 0.30, ClearHead = 0.12, ClearHeadOpen = 0.22, SpinMin = 0.55, SpinAuto = 0.78 },
	Mat = { Ride = 0.14, Base = 0.14, BuildUpTime = 1.2, Lock = 0.2, Post = 0.2, FlatDrift = 0.05,
		HandControl = 0.15, HandControlOpen = 0.25, CradleWindow = 0.45 },
	Exposure = { Sink = 0.26, Bridge = 0.21, HipHeist = 0.24, Passive = 0.06, Criteria = 0.5, Pinned = 0.95 },
}

-- Ползунок тайминга в позициях (см. Shared/Slider.lua)
Config.Slider = {
	Lead = 0.15, -- новая спека начинает действовать через столько секунд (успевает дойти до клиента)
	Speed = { Leg = 0.78, Front = 0.7, Mat = 0.55, Exposure = 0.92 }, -- проходов в секунду
	SpeedJitter = 0.12, -- ± случайно при каждой перестановке зон
	Climax = 0.2, -- +к скорости, когда шкала момента у края (развязка)
	LastSeconds = 20, -- в последние секунды периода
	LastSecondsBonus = 0.1,
	Width = { -- базовая ширина зоны (доля полоски)
		Leg = { o = 0.17, d = 0.15 },
		Front = { o = 0.15, d = 0.15 },
		Mat = { o = 0.16, d = 0.16 },
		Exposure = { o = 0.14, d = 0.12 },
	},
	PerfectFrac = 0.3, -- золотая середина = доля от ширины зоны
	MinW = 0.05,
	MaxW = 0.34,
	Passive = 1.22, -- соперник ничего не держит -> твоя зона шире
	MissShrink = 0.78, -- промах: твоя зона уже...
	MissTime = 2.2, -- ...столько секунд
	Relocate = { 2.0, 3.5 }, -- зоны сами переезжают каждые N проходов
	PerfectBonus = 1.5, -- PERFECT: эффект приёма сильнее
	PerfectRefund = 4, -- и возвращает немного выносливости
	Tutorial = { Width = 1.6, Speed = 0.75 },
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
	FirstPersonFov = 100, -- широкий обзор: видно свои руки и руки соперника
	FirstPersonBack = 0.55, -- камера чуть позади глаз (видны свои плечи и руки)
	FirstPersonUp = 0.3,
	FirstPersonAim = 0.65, -- 0 = смотреть в голову соперника, 1 = в его таз (ниже = видно руки)
	MatDistance = 7.5, -- камера в партере (сбоку-сверху)
	MatHeight = 4.6,
	BattleDistance = 8.5,
	ShotFovKick = 9,
	MaxManualYaw = math.rad(70),
	ManualReturnSpeed = 2.2,
	CinematicDistance = 12,
}

-- Помощь новичку: подсветка начала прохода соперника кольцом на ковре
Config.ShowTelegraph = false

-- Смена уровня у бота длиннее на лёгких уровнях: EASY / MED / HARD
Config.BotShotSlow = { 2.2, 1.5, 1.0 }

-- Обучение
Config.Tutorial = {
	BotShotSlow = 3.2, -- в обучении бот проходит очень медленно
	BotShotEvery = 3.2, -- шаг «защита»: как часто бот проходит
}
-- Кольцо тайминга на нужной кнопке защиты, когда соперник проходит
Config.ShowTimingRing = true

-- Звуки. Свисток: вставь сюда id свистка из Creator Store (rbxassetid://...),
-- пока стоит встроенный звук с высоким тоном.
Config.Sounds = {
	Whistle = "rbxasset://sounds/electronicpingshort.wav",
	WhistlePitch = 2.4,
}

Config.Colors = {
	Skin = { Color3.fromRGB(234, 192, 160), Color3.fromRGB(198, 145, 105), Color3.fromRGB(141, 95, 66), Color3.fromRGB(92, 62, 45) },
	Warmup = Color3.fromRGB(52, 56, 66), -- разминочная форма вне ковра
	WarmupTrim = Color3.fromRGB(180, 180, 186),
	SingletA = Color3.fromRGB(150, 22, 36), -- бордовый
	SingletB = Color3.fromRGB(24, 52, 120), -- синий
	TrimA = Color3.fromRGB(240, 240, 240),
	TrimB = Color3.fromRGB(250, 200, 40),
	AnkleA = Color3.fromRGB(220, 30, 30), -- в фолкстайле: красная лента
	AnkleB = Color3.fromRGB(30, 170, 60), -- зелёная лента
	Shoe = Color3.fromRGB(25, 25, 28),
	Headgear = Color3.fromRGB(20, 20, 22),
	RefShirt = Color3.fromRGB(196, 196, 192),
	RefStripe = Color3.fromRGB(52, 52, 56),
	RefPants = Color3.fromRGB(28, 28, 32),
}

return Config
