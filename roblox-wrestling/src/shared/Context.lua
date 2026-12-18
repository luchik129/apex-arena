--!nonstrict
-- Контекстные кнопки. Кнопок всегда шесть, но что они делают — зависит от позиции.
-- Сервер по этой таблице понимает нажатие, а интерфейс по ней же подписывает кнопки,
-- поэтому надпись на кнопке = ровно то, что произойдёт.
--
-- Слоты (клавиатура / телефон):
--   A1 = J (SINGLE)   A2 = K (DOUBLE)   A3 = L (HIGH C)
--   H  = E (HAND)     D1 = Space (SPRAWL, главное «удержание»)   D2 = F (BLOCK)
--
-- Запись слота: { a = "Действие" (нажатие), l = "НАДПИСЬ", hold = "Удержание",
--                 trig = секунд (действие срабатывает, если держать столько), k = вид прохода }
--
-- Роли в позициях: o — атакующий/верхний (у кого контроль), d — защищающийся/нижний.

local Context = {}

Context.Slots = { "A1", "A2", "A3", "H", "D1", "D2" }
Context.ShotSlot = { A1 = "SingleLeg", A2 = "DoubleLeg", A3 = "HighCrotch" }
Context.SlotOfShot = { SingleLeg = "A1", DoubleLeg = "A2", HighCrotch = "A3" }
Context.Keys = { A1 = "J", A2 = "K", A3 = "L", H = "E", D1 = "Space", D2 = "F" }

local SHORT = { SingleLeg = "SINGLE", DoubleLeg = "DOUBLE", HighCrotch = "HIGH C" }

-- Названия позиций для баннера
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

-- info: { sub = поза нижнего, kind = вид прохода, grip, oppGrip, oppReaching, oppSnapping }
function Context.Get(state, role, info)
	info = info or {}
	local s = {}
	if state == "Neutral" then
		s.A1 = { a = "SingleLeg", l = "SINGLE", hold = "Drive" }
		s.A2 = { a = "DoubleLeg", l = "DOUBLE", hold = "Drive" }
		s.A3 = { a = "HighCrotch", l = "HIGH C", hold = "Drive" }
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
		s.D1 = { a = "Sprawl", l = "SPRAWL", hold = "SprawlHold" }
		s.D2 = { a = "Downblock", l = "BLOCK", hold = "BlockHold" }
	elseif state == "Leg" then
		if role == "o" then
			for slot, shot in pairs(Context.ShotSlot) do
				if shot == info.kind then
					s[slot] = { hold = "Drive", l = "DRIVE" }
				else
					s[slot] = { a = "Chain", l = "→" .. SHORT[shot], k = shot }
				end
			end
		else
			s.D1 = { hold = "HipsBack", l = "HIPS BACK" }
			s.D2 = { a = "Whizzer", l = "WHIZZER" }
		end
	elseif state == "Front" then
		if role == "o" then
			s.D1 = { hold = "Pressure", l = "SPRAWL ON" }
			s.H = { a = "SpinBehind", l = "GO BEHIND" }
			s.D2 = { a = "Release", l = "LET GO" }
		else
			s.D1 = { hold = "HeadUp", l = "HEAD UP" }
			s.H = { a = "ClearHead", l = "CLEAR HEAD" }
			for slot, shot in pairs(Context.ShotSlot) do
				s[slot] = { a = "ReShot", l = "RE-" .. SHORT[shot], k = shot }
			end
		end
	elseif state == "Mat" then
		local sub = info.sub or "Base"
		if role == "o" then
			s.A3 = { a = "Cradle", l = "CRADLE" }
			s.H = { trig = 0.5, a = "Cut", l = "CUT (HOLD)" }
			if sub == "Base" then
				s.A1 = { a = "Breakdown", l = "BREAK DOWN" }
				s.D1 = { hold = "Ride", l = "RIDE" }
				s.D2 = { a = "Tilt", l = "TILT" }
			elseif sub == "Flat" then
				s.A2 = { a = "HalfNelson", l = "HALF" }
				s.D1 = { hold = "Ride", l = "RIDE" }
				s.D2 = { a = "Tilt", l = "TILT" }
			elseif sub == "Up" then
				s.D1 = { hold = "Lock", l = "LOCK HANDS" }
				s.D2 = { a = "MatReturn", l = "MAT RETURN" }
				s.A3 = nil
			elseif sub == "Sit" then
				s.A1 = { a = "Breakdown", l = "RE-CHOP" }
				s.D1 = { hold = "Ride", l = "RIDE" }
			end
		else
			if sub == "Base" then
				s.A1 = { a = "StandUp", l = "STAND UP" }
				s.A2 = { a = "SitOut", l = "SIT-OUT" }
				s.A3 = { a = "Switch", l = "SWITCH" }
				s.H = { a = "HandControl", l = "HANDS" }
				s.D1 = { hold = "Base", l = "BASE" }
				s.D2 = { a = "Granby", l = "GRANBY" }
			elseif sub == "Flat" then
				s.D1 = { hold = "BuildUp", l = "BUILD UP" }
				s.H = { a = "HandControl", l = "HANDS" }
			elseif sub == "Up" then
				s.H = { a = "CutHands", l = "CUT HANDS" }
				s.D1 = { hold = "Post", l = "HIP OUT" }
				s.D2 = { a = "Granby", l = "GRANBY" }
			elseif sub == "Sit" then
				s.A2 = { a = "TurnIn", l = "TURN IN" }
				s.A3 = { a = "Switch", l = "SWITCH" }
				s.H = { a = "HandControl", l = "HANDS" }
				s.D1 = { hold = "Base", l = "BASE" }
			end
		end
	elseif state == "Exposure" then
		if role == "o" then
			s.D1 = { hold = "Sink", l = "SINK IT" }
		else
			s.D1 = { hold = "Bridge", l = "BRIDGE" }
			s.D2 = { a = "HipHeist", l = "HIP HEIST" }
		end
	end
	return s
end

-- Понятная подпись позиции для баннера («что сейчас происходит и кто кого»)
function Context.Banner(state, role, info)
	info = info or {}
	if state == "Leg" then
		return role == "o" and ("YOU HAVE THE LEG — HOLD DRIVE") or ("HE HAS YOUR LEG — HIPS BACK!")
	elseif state == "Front" then
		return role == "o" and "YOU HAVE HIS HEAD — GO BEHIND" or "HE HAS YOUR HEAD — HEAD UP!"
	elseif state == "Mat" then
		local sub = info.sub or "Base"
		if role == "o" then
			if sub == "Flat" then
				return "TOP · HE'S FLAT — TURN HIM (HALF)"
			elseif sub == "Up" then
				return "TOP · HE'S STANDING — MAT RETURN!"
			end
			return "TOP · RIDE & BREAK HIM DOWN"
		else
			if sub == "Flat" then
				return "BOTTOM · FLAT — BUILD UP!"
			elseif sub == "Up" then
				return "BOTTOM · UP — CUT HANDS = ESCAPE"
			elseif sub == "Sit" then
				return "BOTTOM · SAT OUT — TURN IN / SWITCH"
			end
			return "BOTTOM · GET OUT: STAND UP / SIT-OUT / SWITCH"
		end
	elseif state == "Exposure" then
		return role == "o" and "HE'S ON HIS BACK — SINK IT!" or "ON YOUR BACK — BRIDGE!"
	end
	return Context.StateName[state] or ""
end

return Context
