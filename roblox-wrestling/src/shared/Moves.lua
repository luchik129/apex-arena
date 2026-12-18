--!nonstrict
-- Тайминги приёмов. Сервер решает исход по этим числам, клиент по ним же анимирует.
--
-- Проход (shot):
--   windup   — смена уровня (присед). В это время ещё можно доворачиваться к сопернику.
--   shoot    — проход (рывок вперёд). Направление зафиксировано: соперник может отойти/обойти.
--   contact  = windup + shoot — момент касания. Тут сервер решает исход.
--   range    — с какой дистанции (между корнями) вообще можно начинать проход.
--   contactDist — на какой дистанции атакующий останавливается у соперника.
--   reachOk  — максимальная дистанция в момент контакта, чтобы проход «долетел».
--   defense  — окна защиты: насколько РАНЬШЕ момента контакта надо нажать (early..late),
--              perfect — «идеальный» отрезок внутри окна (больше бонус).

local Moves = {}

Moves.Shots = {
	SingleLeg = {
		label = "SINGLE LEG",
		windup = 0.14,
		shoot = 0.26,
		range = { 2.8, 6.8 },
		contactDist = 1.85,
		reachOk = 2.7,
		windupStep = 3, -- скорость подшага во время смены уровня
		defense = {
			Downblock = { early = 0.36, late = 0.04, perfect = { 0.1, 0.24 } },
			Sprawl = { early = 0.3, late = 0.1, perfect = { 0.14, 0.22 } },
		},
		finish = "TD_Single",
	},
	DoubleLeg = {
		label = "DOUBLE LEG",
		windup = 0.2,
		shoot = 0.3,
		range = { 3.0, 7.6 },
		contactDist = 1.95,
		reachOk = 2.8,
		windupStep = 2.5,
		defense = {
			Sprawl = { early = 0.44, late = 0.05, perfect = { 0.12, 0.28 } },
			Downblock = { early = 0.28, late = 0.1, perfect = { 0.14, 0.2 } },
		},
		finish = "TD_Double",
	},
	HighCrotch = {
		label = "HIGH CROTCH",
		windup = 0.17,
		shoot = 0.27,
		range = { 2.8, 6.4 },
		contactDist = 1.75,
		reachOk = 2.6,
		windupStep = 3,
		-- из захвата/контроля рук high crotch заходит быстрее
		tieWindupScale = 0.65,
		defense = {
			Sprawl = { early = 0.38, late = 0.06, perfect = { 0.1, 0.26 } },
			Downblock = { early = 0.32, late = 0.07, perfect = { 0.1, 0.22 } },
		},
		finish = "TD_HighCrotch",
	},
}

-- Одиночные действия: busy — сколько нельзя делать другое, lockMove — нельзя ходить
Moves.Actions = {
	Sprawl = { busy = 0.72, lockMove = 0.72, push = -0.9 },
	Downblock = { busy = 0.48, lockMove = 0.4 },
	Reach = { busy = 0.34, lockMove = 0 },
	Parry = { busy = 0.26, lockMove = 0 },
	Snap = { busy = 0.42, lockMove = 0.3 },
	Clear = { busy = 0.3, lockMove = 0 },
	Stunned = { busy = 0.4, lockMove = 0.25 },
	Snapped = { busy = 0.5, lockMove = 0.45 },
	Whiff = { busy = 0.8, lockMove = 0.8 },
	Fake = { busy = 0.24, lockMove = 0.12 }, -- финт: смена уровня без прохода
	Bit = { busy = 0.55, lockMove = 0.55 }, -- «купился» на финт (спрол/даунблок в пустоту)
	WristGrab = { busy = 0.2, lockMove = 0 },
}

-- Проход: удержание кнопки после нажатия = «дожим» (drive): проход летит дальше и
-- в клинче сразу сильнее. Повторное нажатие той же кнопки (или HAND) во время
-- смены уровня = ФИНТ. Нажатие другой кнопки прохода во время смены уровня = смена прохода.
Moves.Drive = {
	extraReach = 0.8, -- насколько дальше «долетает» проход при удержании
	startBonus = 0.1, -- стартовый бонус в клинче за ноги
}
Moves.FakeGrace = 0.05 -- финт засчитывается, если нажат не позже конца смены уровня + это
Moves.BitWindow = 0.45 -- защита, начатая за столько до/во время финта, «покупается»
Moves.FakeOpening = 0.9 -- после удачного финта столько секунд следующий проход быстрее
Moves.FakeOpeningScale = 0.55

-- Расположение в позициях (студы, относительно «якоря»)
Moves.MatOffset = { 1.3, -0.25 } -- верхний относительно нижнего в партере: (вправо, вперёд)
Moves.FrontDist = 2.25 -- захват головы: дистанция между корнями

-- Чем заканчивается клинч за ноги (тейкдаун) и как приземляется соперник
--   seq — связка-добивание; land — поза нижнего после; flight — бросок с полётом (на спину)
Moves.Finish = {
	SingleLeg = { seq = "TD_Single", land = "Base", cradle = true, label = "SINGLE LEG" },
	DoubleLeg = { seq = "TD_Double", land = "Base", label = "DOUBLE LEG",
		-- дожал с удержанием и силами — «бласт»: соперник летит на спину
		blast = { land = "Exposure", ang = 0.5, kind = "Blast", label = "BLAST DOUBLE" } },
	HighCrotch = { seq = "TD_HighCrotch", land = "Base", label = "HIGH CROTCH",
		blast = { land = "Exposure", ang = 0.35, kind = "Tilt", label = "LIFT & RETURN" } },
}

-- Парные связки (оба борца, позиции считаются от «якоря» — корня атакующего A,
-- соперник D стоит на дистанции dDist лицом к A).
-- final — где окажутся корни после связки: x (вправо), f (вперёд), yaw (градусы, влево +).
Moves.Sequences = {
	TD_Double = { dur = 1.5, dDist = 1.95, scorer = "A",
		final = { A = { -0.25, 1.75, 270 }, D = { 0, 3.05, 270 } } },
	TD_Single = { dur = 1.6, dDist = 1.85, scorer = "A",
		final = { A = { -0.25, 1.75, 270 }, D = { 0, 3.05, 270 } } },
	TD_HighCrotch = { dur = 1.5, dDist = 1.75, scorer = "A",
		final = { A = { -0.25, 1.75, 270 }, D = { 0, 3.05, 270 } } },
	-- защита сработала: атакующий застрял внизу, у защитника есть шанс зайти за спину
	Stuffed_Sprawl = { dur = 1.1, dDist = 1.9, goBehind = { 0.22, 0.95 },
		final = { A = { 0, -0.6, 0 }, D = { 0, 3.3, 180 } } },
	Stuffed_Block = { dur = 0.9, dDist = 1.85, goBehind = { 0.18, 0.75 },
		final = { A = { 0, -0.5, 0 }, D = { 0, 3.2, 180 } } },
	GoBehind = { dur = 1.05, dDist = 1.9, scorer = "D",
		final = { A = { 0, 0, 0 }, D = { 1.3, -0.25, 0 } } },
}

-- Хендфайт
Moves.Hand = {
	Reach = true, Snap = true, Clear = true, Parry = true,
}

-- Какие кнопки есть (порядок — для подсказок)
Moves.Inputs = { "Hand", "SingleLeg", "DoubleLeg", "HighCrotch", "Sprawl", "Downblock" }

return Moves
