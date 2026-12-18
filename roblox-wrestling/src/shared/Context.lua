--!nonstrict
-- Управление «по флоу»: всего ТРИ кнопки, что они делают — решает ситуация.
--
--   A (атака)  — главный приём сейчас: проход / дожим / выход снизу / ломка сверху.
--                 ТАП = рывок (сильнее в «окно»), ДЕРЖАТЬ = давить (драйв) там, где это есть.
--   D (держать) — защита и контроль: спрол / база / мост / наезд. Почти всегда держится.
--   H (руки)   — руки и второй приём: захват/отбив/снэп в стойке, тилт, sit-out, granby…
--
-- Игра сама выбирает технику по ситуации:
--   * проход: держишь шею → high crotch, держишь запястье → single, идёшь вбок → single
--     (под углом), иначе → double;
--   * защита: под double/high crotch → спрол, под single → даунблок (вовремя нажми D);
--   * в позициях кнопки подписаны тем, что произойдёт.
--
-- Запись слота: { a = "Действие" (нажатие), l = "НАДПИСЬ", hold = "Удержание",
--                 tap = "НАДПИСЬ ТАПА" (если у кнопки есть и тап, и удержание), k = вид прохода }
-- У кнопки с тапом и удержанием в позициях действие срабатывает на КОРОТКИЙ тап (< TapMax),
-- а долгое нажатие — только удержание.
--
-- Роли в позициях: o — атакующий/верхний (у кого контроль), d — защищающийся/нижний.

local Context = {}

Context.Slots = { "A", "D", "H" }
Context.Keys = { A = "J", D = "Space", H = "E" }
Context.TapMax = 0.22

local SHORT = { SingleLeg = "SINGLE", DoubleLeg = "DOUBLE", HighCrotch = "HIGH C" }
Context.ShotShort = SHORT

-- Названия позиций
Context.StateName = {
	Neutral = "NEUTRAL",
	Leg = "LEG ATTACK",
	Front = "FRONT HEADLOCK",
	Mat = "TOP / BOTTOM",
	Exposure = "BACK EXPOSURE",
	Trans = "",
	Stopped = "",
	Choice = "CHOICE",
	Over = "FINAL",
}

-- Качание корпуса (одинаковое у сервера и клиентов: функция времени сервера).
-- sway > +Opening — окно атакующего/верхнего, sway < -Opening — окно нижнего/защитника.
function Context.Sway(t, seed)
	seed = seed or 0
	return 0.75 * math.sin(t * 3.9 + seed) + 0.25 * math.sin(t * 8.7 + seed * 2.3)
end

-- Какой проход получится (одинаково на сервере и в предсказании клиента).
-- lateral — скорость вбок относительно соперника (студ/с).
function Context.PickShot(grip, lateral)
	if grip == "Collar" then
		return "HighCrotch"
	elseif grip == "Wrist" then
		return "SingleLeg"
	elseif math.abs(lateral or 0) > 2.5 then
		return "SingleLeg"
	end
	return "DoubleLeg"
end

-- Какая защита нужна против прохода (у которой окно шире)
function Context.PickDefense(shotDef)
	if not shotDef then
		return "Sprawl"
	end
	local best, size = "Sprawl", -1
	for name, win in pairs(shotDef.defense) do
		if win.early - win.late > size then
			best, size = name, win.early - win.late
		end
	end
	return best
end

-- Следующая проводка при «связке» в позиции ноги
Context.ChainNext = { SingleLeg = "DoubleLeg", DoubleLeg = "SingleLeg", HighCrotch = "DoubleLeg" }

-- info: { sub, kind, grip, oppGrip, oppReaching, oppSnapping, shot (какой проход выйдет),
--         oppShot (какой проход идёт на тебя), cradle (окно колыбели открыто) }
function Context.Get(state, role, info)
	info = info or {}
	local s = {}
	if state == "Neutral" then
		s.A = { a = "Shoot", l = SHORT[info.shot or "DoubleLeg"], hold = "Drive" }
		local hl = "TIE UP"
		if info.oppSnapping then
			hl = "CLEAR"
		elseif info.oppReaching then
			hl = "PARRY"
		elseif info.grip == "Collar" then
			hl = "SNAP"
		elseif info.oppGrip == "Wrist" then
			hl = "PRY FREE"
		elseif info.oppGrip == "Collar" then
			hl = "STRIP"
		elseif info.grip == "Wrist" then
			hl = "WRIST"
		end
		s.H = { a = "Hand", l = hl }
		local dl = "SPRAWL"
		if info.oppShot == "SingleLeg" then
			dl = "BLOCK"
		end
		s.D = { a = "Defend", l = dl, hold = "DefHold" }
	elseif state == "Leg" then
		if role == "o" then
			s.A = { hold = "Drive", l = "DRIVE", a = "Chain", tap = "FINISH", k = Context.ChainNext[info.kind or "DoubleLeg"] }
		else
			s.D = { hold = "HipsBack", l = "HIPS BACK" }
			s.A = { a = "Whizzer", l = "WHIZZER" }
		end
	elseif state == "Front" then
		if role == "o" then
			s.D = { hold = "Pressure", l = "SPRAWL ON" }
			s.A = { a = "SpinBehind", l = "GO BEHIND" }
			s.H = { a = "Release", l = "LET GO" }
		else
			s.D = { hold = "HeadUp", l = "HEAD UP" }
			s.A = { a = "ReShot", l = "RE-SHOT", k = "DoubleLeg" }
			s.H = { a = "ClearHead", l = "CLEAR HEAD" }
		end
	elseif state == "Mat" then
		local sub = info.sub or "Base"
		if role == "o" then
			if sub == "Base" then
				s.D = { hold = "Ride", l = "RIDE" }
				s.A = { a = "Breakdown", l = "BREAK DOWN" }
				s.H = { a = "Tilt", l = "TILT" }
			elseif sub == "Flat" then
				s.D = { hold = "Ride", l = "RIDE" }
				s.A = { a = "HalfNelson", l = "HALF NELSON" }
				s.H = { a = "Tilt", l = "TILT" }
			elseif sub == "Up" then
				s.D = { hold = "Lock", l = "LOCK HANDS" }
				s.A = { a = "MatReturn", l = "MAT RETURN" }
			elseif sub == "Sit" then
				s.D = { hold = "Ride", l = "RIDE" }
				s.A = { a = "Breakdown", l = "RE-CHOP" }
			end
			-- нога соперника «сложена» — колыбель прямо сейчас
			if info.cradle and sub ~= "Up" then
				s.A = { a = "Cradle", l = "CRADLE!" }
			end
		else
			if sub == "Base" then
				s.D = { hold = "Base", l = "BASE" }
				s.A = { a = "StandUp", l = "STAND UP" }
				s.H = { a = "SitOut", l = "SIT-OUT" }
			elseif sub == "Flat" then
				s.D = { hold = "BuildUp", l = "BUILD UP" }
				s.A = { a = "HandControl", l = "FIGHT HANDS" }
			elseif sub == "Up" then
				s.D = { hold = "Post", l = "HIP OUT" }
				s.A = { a = "CutHands", l = "CUT HANDS" }
				s.H = { a = "Granby", l = "GRANBY" }
			elseif sub == "Sit" then
				s.D = { hold = "Base", l = "BASE" }
				s.A = { a = "TurnIn", l = "TURN IN" }
				s.H = { a = "Switch", l = "SWITCH" }
			end
		end
	elseif state == "Exposure" then
		if role == "o" then
			s.D = { hold = "Sink", l = "SINK IT" }
		else
			s.D = { hold = "Bridge", l = "BRIDGE" }
			s.A = { a = "HipHeist", l = "HIP HEIST" }
		end
	end
	return s
end

-- Шкала момента: что значат её концы именно сейчас (слева — твоя цель, справа — его)
function Context.MeterGoals(state, role, info)
	info = info or {}
	local o, d
	if state == "Leg" then
		o, d = "TAKEDOWN", "SPRAWL OUT"
	elseif state == "Front" then
		o, d = "GO BEHIND", "HEAD OUT"
	elseif state == "Mat" then
		local sub = info.sub or "Base"
		if sub == "Up" then
			o, d = "MAT RETURN", "ESCAPE"
		elseif sub == "Flat" then
			o, d = "TURN HIM", "BUILD UP"
		elseif sub == "Sit" then
			o, d = "BREAK DOWN", "ESCAPE"
		else
			o, d = "BREAK DOWN", "GET UP"
		end
	elseif state == "Exposure" then
		o, d = "PIN", "OFF BACK"
	else
		return nil, nil
	end
	if role == "o" then
		return o, d
	end
	return d, o
end

-- Короткая подсказка «что делать сейчас» (одна строка)
function Context.Banner(state, role, info)
	info = info or {}
	if state == "Leg" then
		return role == "o" and "YOU HAVE HIS LEG" or "HE HAS YOUR LEG"
	elseif state == "Front" then
		return role == "o" and "YOU HAVE HIS HEAD" or "HE HAS YOUR HEAD"
	elseif state == "Mat" then
		local sub = info.sub or "Base"
		if role == "o" then
			if info.cradle and sub ~= "Up" then
				return "CRADLE CHANCE!"
			elseif sub == "Flat" then
				return "TOP · HE'S FLAT"
			elseif sub == "Up" then
				return "TOP · HE'S STANDING"
			end
			return "TOP"
		else
			if sub == "Flat" then
				return "BOTTOM · FLAT"
			elseif sub == "Up" then
				return "BOTTOM · ON YOUR FEET"
			elseif sub == "Sit" then
				return "BOTTOM · SAT OUT"
			end
			return "BOTTOM"
		end
	elseif state == "Exposure" then
		return role == "o" and "HE'S ON HIS BACK" or "ON YOUR BACK!"
	end
	return Context.StateName[state] or ""
end

return Context
