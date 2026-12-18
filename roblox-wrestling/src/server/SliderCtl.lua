--!nonstrict
-- Серверная часть ползунка тайминга: строит «спеку» под ситуацию, рассылает её через атрибут
-- папки матча "Slider" и судит нажатия по метке времени (см. Shared/Slider.lua).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Slider = require(Shared:WaitForChild("Slider"))

local SliderCtl = {}

local BATTLE = { Leg = true, Front = true, Mat = true, Exposure = true }

local function now()
	return workspace:GetServerTimeNow()
end

local function rnd(a, b)
	return a + math.random() * (b - a)
end

function SliderCtl.Install(Match)
	-- ширина зоны роли с учётом ситуации
	function Match:SliderWidth(role, t)
		local C = Config.Slider
		local st = self.st
		local base = (C.Width[self.state] or C.Width.Leg)[role]
		local me = (role == "o") and st.o or st.d
		local him = (role == "o") and st.d or st.o
		if not me or not him then
			return base
		end
		local S, P = Config.Stamina, Config.Push
		local why = {}
		local w = base
		-- выносливость: свой газ сужает, газ соперника расширяет
		w = w * (0.72 + 0.4 * me.stamina / 100) * (1.28 - 0.4 * him.stamina / 100)
		if me.stamina < S.Tired then
			table.insert(why, "-TIRED")
		end
		if him.stamina < S.Tired then
			table.insert(why, "+HE'S TIRED")
		end
		-- инерция: кто ведёт по шкале
		local lead = (role == "o") and (st.m or 0.5) or (1 - (st.m or 0.5))
		w = w * (0.86 + 0.28 * lead)
		if lead > 0.68 then
			table.insert(why, "+LEADING")
		end
		-- WASD: давишь в нужную сторону — шире, в обратную — уже
		local a = self:PushAlign(me, role)
		if a > 0.3 then
			w = w * (1 + P.Wider * a * ((me.stamina < S.Tired) and 0.5 or 1))
			table.insert(why, "+PUSH")
		elseif a < -0.3 then
			w = w * (1 + P.Narrower * a)
			table.insert(why, "-WRONG WAY")
		end
		-- соперник пассивен (ничего не держит)
		if not self:CurrentHold(him) then
			w = w * C.Passive
		end
		-- недавний промах
		if (me.slMissUntil or 0) > t then
			w = w * C.MissShrink
			table.insert(why, "-MISSED")
		end
		st.slWhy = st.slWhy or {}
		st.slWhy[role] = table.concat(why, ",")
		if self.tut then
			w = w * C.Tutorial.Width
		end
		return math.clamp(w, C.MinW, C.MaxW)
	end

	function Match:SliderSpeed(t)
		local C = Config.Slider
		local st = self.st
		local v = C.Speed[self.state] or 0.7
		v = v * (st.slJit or 1)
		if math.abs((st.m or 0.5) - 0.5) > 0.3 then
			v = v + C.Climax
		end
		if self.running and self.clockLeft < C.LastSeconds then
			v = v + C.LastSecondsBonus
		end
		if self.tut then
			v = v * C.Tutorial.Speed
		end
		return v
	end

	-- дрожь от усталости (общая для полоски — по самому уставшему)
	function Match:SliderWobble()
		local st = self.st
		local s = 100
		for _, w in ipairs({ st.o, st.d }) do
			if w then
				s = math.min(s, w.stamina)
			end
		end
		return 0.02 + 0.07 * (1 - s / 100)
	end

	-- новое место для зоны роли, не пересекаясь с зоной другой роли
	local function placeZone(w, otherC, otherW)
		for _ = 1, 12 do
			local c = rnd(w * 0.5 + 0.03, 1 - w * 0.5 - 0.03)
			if not otherC or math.abs(c - otherC) >= (w + otherW) * 0.5 + 0.06 then
				return c
			end
		end
		-- не нашли — ставим на противоположную половину
		if otherC and otherC > 0.5 then
			return math.max(w * 0.5 + 0.03, otherC - (w + otherW) * 0.5 - 0.06)
		end
		return math.min(1 - w * 0.5 - 0.03, (otherC or 0.3) + (w + otherW) * 0.5 + 0.06)
	end

	-- собрать и разослать новую спеку. relocate: nil (оставить места), "o", "d" или "both"
	function Match:SliderRebuild(relocate)
		local st = self.st
		if not BATTLE[self.state] or not st.o or not st.d then
			return
		end
		local C = Config.Slider
		local t = now()
		local f = t + C.Lead
		local cur = st.sl
		-- фаза непрерывна: продолжаем с того места, где бегунок окажется к моменту f
		local p = cur and Slider.Phase(Slider.At(cur, st.slPrev, f), f) or (math.random() * 2)
		if relocate then
			st.slJit = 1 + rnd(-C.SpeedJitter, C.SpeedJitter)
		end
		local spec = { f = f, p = p, v = self:SliderSpeed(t), wb = self:SliderWobble() }
		spec.ow = self:SliderWidth("o", t)
		spec.dw = self:SliderWidth("d", t)
		spec.op = math.max(0.022, spec.ow * C.PerfectFrac)
		spec.dp = math.max(0.022, spec.dw * C.PerfectFrac)
		local oc = cur and cur.oc or nil
		local dc = cur and cur.dc or nil
		if relocate == "both" or not oc or not dc then
			oc = placeZone(spec.ow, nil, 0)
			dc = placeZone(spec.dw, oc, spec.ow)
		elseif relocate == "o" then
			oc = placeZone(spec.ow, dc, spec.dw)
		elseif relocate == "d" then
			dc = placeZone(spec.dw, oc, spec.ow)
		end
		-- ширина могла вырасти — не даём зонам налезть друг на друга
		local gap = (spec.ow + spec.dw) * 0.5 + 0.02
		if math.abs(oc - dc) < gap then
			if relocate == "d" then
				dc = placeZone(spec.dw, oc, spec.ow)
			else
				oc = placeZone(spec.ow, dc, spec.dw)
			end
		end
		spec.oc, spec.dc = oc, dc
		if relocate then
			st.slNextPhase = p + rnd(C.Relocate[1], C.Relocate[2]) * 2
		end
		-- старая спека нужна для нажатий, сделанных до f
		if cur then
			st.slPrev = (t < cur.f and st.slPrev) and st.slPrev or cur
		end
		st.sl = spec
		st.slT = t
		self.folder:SetAttribute("Slider", Slider.Pack(spec))
		-- почему зоны такие (для подписей в интерфейсе)
		self.folder:SetAttribute("SlWhyO", st.slWhy and st.slWhy.o or "")
		self.folder:SetAttribute("SlWhyD", st.slWhy and st.slWhy.d or "")
	end

	-- вход в позицию / смена под-позиции
	function Match:SliderReset()
		local st = self.st
		if not BATTLE[self.state] then
			self.folder:SetAttribute("Slider", "")
			self.folder:SetAttribute("SlWhyO", "")
			self.folder:SetAttribute("SlWhyD", "")
			return
		end
		st.sl = nil
		st.slPrev = nil
		self:SliderRebuild("both")
	end

	-- каждый кадр позиции: авто-перестановка и пересчёт ширины
	function Match:SliderUpdate(t)
		local st = self.st
		if not st.sl then
			return self:SliderReset()
		end
		local spec = Slider.At(st.sl, st.slPrev, t)
		if st.slNextPhase and Slider.Phase(spec, t) >= st.slNextPhase then
			return self:SliderRebuild("both")
		end
		if t - (st.slT or 0) > 0.3 then
			local C = Config.Slider
			local ow, dw = self:SliderWidth("o", t), self:SliderWidth("d", t)
			local v = self:SliderSpeed(t)
			local whyChanged = st.slWhy and (st.slWhy.o ~= (self.folder:GetAttribute("SlWhyO") or "")
				or st.slWhy.d ~= (self.folder:GetAttribute("SlWhyD") or ""))
			if whyChanged or math.abs(ow - st.sl.ow) > 0.012 or math.abs(dw - st.sl.dw) > 0.012 or math.abs(v - st.sl.v) > 0.03
				or math.abs(self:SliderWobble() - st.sl.wb) > 0.02 then
				self:SliderRebuild(nil)
			else
				st.slT = t - 0.15 -- проверим ещё раз чуть позже
			end
			local _ = C
		end
	end

	-- суд нажатия: "perfect" | "good" | nil. Зона того, кто нажал, после попытки переезжает.
	function Match:SliderJudge(w, role, t)
		local st = self.st
		local spec = Slider.At(st.sl, st.slPrev, t)
		local q = Slider.Hit(spec, t, role)
		if not q then
			w.slMissUntil = t + Config.Slider.MissTime
		end
		self:SliderRebuild(role)
		return q
	end
end

return SliderCtl
