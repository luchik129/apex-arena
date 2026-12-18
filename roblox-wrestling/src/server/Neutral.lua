--!nonstrict
-- Нейтральная стойка: хендфайт, проходы (с удержанием-«дожимом», финтами и сменой прохода),
-- защиты (спрол/даунблок, можно держать), исход прохода в момент контакта.
-- Это «примесь» к Match: Neutral.Install(Match) добавляет методы.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Context = require(Shared:WaitForChild("Context"))

local Neutral = {}

local function now()
	return workspace:GetServerTimeNow()
end

local function flatDist(a, b)
	local d = a.Position - b.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

-- лучшая защита против прохода (у которой окно шире)
local function bestDefense(m)
	local best, size = nil, -1
	for name, win in pairs(m.defense) do
		if win.early - win.late > size then
			best, size = name, win.early - win.late
		end
	end
	return best
end
Neutral.BestDefense = bestDefense

function Neutral.Install(Match)
	--------------------------------------------------------------------------------------
	-- Нажатия
	--------------------------------------------------------------------------------------
	-- Какой проход выйдет сейчас: по хвату и по движению вбок относительно соперника
	function Match:PickShot(w, opp)
		local lateral = 0
		local ok, vel = pcall(function()
			return w.root.AssemblyLinearVelocity
		end)
		if ok and typeof(vel) == "Vector3" and opp and opp.root then
			local to = opp.root.Position - w.root.Position
			to = Vector3.new(to.X, 0, to.Z)
			if to.Magnitude > 0.01 then
				local right = to.Unit:Cross(Vector3.yAxis)
				lateral = vel:Dot(right)
			end
		end
		return Context.PickShot(w.grip, lateral)
	end

	function Match:NeutralPress(w, opp, slot, t)
		local sh = w.shot
		if sh then
			-- во время смены уровня: ещё раз A (или H) = финт
			local inWindup = t <= sh.t0 + sh.windup + Moves.FakeGrace
			if inWindup and slot ~= "D" then
				return self:FakeShot(w, opp, t)
			end
			return
		end
		if t < w.busyUntil - Config.Net.BusyTolerance then
			return self:Reject(w, slot, "busy")
		end
		local incoming = opp.shot and t <= opp.shot.contact + 0.05
		if slot == "S" and incoming then
			-- соперник уже проходит: «вниз» = защита
			local def = Context.PickDefense(opp.shot.def)
			self:StartDefense(w, def, slot, t)
		elseif slot == "S" then
			self:StartShot(w, opp, self:PickShot(w, opp), slot, t)
		elseif slot == "A" then
			self:Feint(w, opp, t)
		elseif slot == "D" then
			-- защита подбирается под проход соперника (спрол / даунблок), решает тайминг
			local def = Context.PickDefense(opp.shot and opp.shot.def or nil)
			self:StartDefense(w, def, slot, t)
		elseif slot == "H" then
			self:HandAction(w, opp, t)
		end
	end

	function Match:NeutralRelease(w, opp, slot, t)
		local d = w.defense
		if d and d.slot == slot and d.held then
			local base = Moves.Actions[d.name]
			w.busyUntil = math.max(d.t + base.busy, t + 0.25)
			w.lockUntil = math.max(d.t + base.lockMove, t + 0.2)
			d.held = false
			d.releasedAt = t
		end
		if slot == "H" then
			if w.grip == "Wrist" then
				self:SetGrip(w, nil)
			end
			w.parryT = nil
			w.pryT = nil
		end
	end

	--------------------------------------------------------------------------------------
	-- Проходы
	--------------------------------------------------------------------------------------
	-- Насколько окно защиты уже обычного (1 = полное): хендфайт, снэп, хват за запястье,
	-- проход после финта, усталость защитника. Одна формула для суда и для кольца на кнопке.
	function Match:DefWindowScale(w, opp, shot)
		local scale = 1 - Config.Hands.DefenseWindowPenaltyAtMax * math.max(0, self:AdvFor(w)) / 100
		if shot.contact < opp.snappedUntil then
			scale = scale * (1 - Config.Hands.SnappedDefensePenalty)
		end
		if shot.wrist then
			scale = scale * 0.8
		end
		if shot.fakeBoost then
			scale = scale * 0.75
		end
		-- WASD: проход «с угла» (кружил перед ним) и защитник, отходящий назад
		local P = Config.Push
		if shot.angle then
			scale = scale * P.Angle
		end
		local op = opp.push
		if op and op.f <= -P.HoldAt and now() - op.t < P.Stale then
			scale = scale * P.BackOff
		end
		return scale * (0.6 + 0.4 * self:Eff(opp))
	end

	function Match:StartShot(w, opp, name, slot, t, opts)
		opts = opts or {}
		local m = Moves.Shots[name]
		if not opts.free then
			if w.stamina < Config.Stamina.Gassed then
				self:Gassed(w)
				return self:Reject(w, slot, "gassed")
			end
			if not self:Spend(w, name) then
				return self:Reject(w, slot, "gassed")
			end
		end
		local scale = 1 - Config.Hands.WindupBonusAtMax * math.max(0, self:AdvFor(w)) / 100
		if name == "HighCrotch" and w.grip == "Collar" and m.tieWindupScale then
			scale = scale * m.tieWindupScale
		end
		local wrist = (w.grip == "Wrist")
		if wrist and name == "SingleLeg" then
			scale = scale * 0.65
		end
		if (w.fakeOpening or 0) > t then
			scale = scale * Moves.FakeOpeningScale
		end
		scale = scale * (1 + 0.4 * (1 - w.stamina / Config.Stamina.Max))
		-- WASD: проход на шаге вперёд готовится быстрее
		local P = Config.Push
		local push = w.push
		if push and push.f >= P.HoldAt and t - push.t < P.Stale then
			scale = scale * P.Penetration
		end
		scale = scale * (opts.scale or 1)
		-- бот проходит медленнее на лёгких уровнях (и совсем медленно в обучении) — успеваешь понять
		if w.bot then
			scale = scale * ((self.tut and Config.Tutorial.BotShotSlow) or Config.BotShotSlow[self.botLevel] or 1)
		end
		local windup = m.windup * scale
		local contact = t + windup + m.shoot
		local speed = (m.windup + m.shoot) / (windup + m.shoot)
		self:SetGrip(w, nil)
		w.defense = nil
		w.reachPending = false
		w.snapPending = false
		w.lastAttempt = t
		local shot = { name = name, slot = slot, t0 = t, windup = windup, contact = contact, def = m,
			wrist = wrist, fakeBoost = (w.fakeOpening or 0) > t,
			angle = (w.lastSide ~= nil and t - w.lastSide <= P.AngleTime) }
		if shot.angle and not w.bot then
			self:Fx("ANGLE!", w, "info")
		end
		-- ws — окно защиты для кольца у соперника (сужается от хендфайта, финта, его усталости)
		local id = self:SetAction(w, name, t, windup + m.shoot + 2, windup + m.shoot + 2, speed,
			{ ws = math.floor(self:DefWindowScale(w, opp, shot) * 100 + 0.5) / 100 })
		shot.id = id
		w.shot = shot
		self:After(contact + Config.Net.ResolveGrace, function()
			self:ResolveShot(w, id)
		end)
		if opp.bot then
			opp.bot:OnOpponentShot(w.shot)
		end
	end

	-- Финт: повторное нажатие той же кнопки (или HAND) во время смены уровня
	function Match:FakeShot(w, opp, t)
		local sh = w.shot
		w.shot = nil
		self:Spend(w, "Fake", true)
		w.lastAttempt = t
		local A = Moves.Actions.Fake
		self:SetAction(w, "Fake", t, A.busy, A.lockMove)
		local d = opp.defense
		if d and d.t >= sh.t0 - 0.12 and d.t <= t + 0.08 then
			-- соперник «купился»: его защита ушла в пустоту
			local B = Moves.Actions.Bit
			opp.defense = nil
			opp.busyUntil = math.max(opp.busyUntil, now() + B.busy)
			opp.lockUntil = math.max(opp.lockUntil, now() + B.lockMove)
			opp.bitUntil = now() + B.busy
			self:Drain(opp, 5)
			w.fakeOpening = now() + Moves.FakeOpening
			self:AddAdv(w, 14)
			self:Fx("FAKE — HE BIT!", w, "fake")
			if self.TutEvent then
				self:TutEvent("bit", w)
			end
		else
			self:Fx("FAKE", w, "fake")
		end
		if opp.bot then
			opp.bot:OnOpponentFake()
		end
	end

	-- Финт с места (Q): ложная смена уровня. Если соперник ушёл в защиту — «купился»:
	-- он застрял, а твой следующий проход быстрее и его окна уже.
	function Match:Feint(w, opp, t)
		if not self:Spend(w, "Fake", true) then
			return self:Reject(w, "A", "gassed")
		end
		w.lastAttempt = t
		local A = Moves.Actions.Fake
		self:SetAction(w, "Fake", t, A.busy, A.lockMove)
		local myEpoch = self.epoch
		if opp.bot then
			-- бот видит «смену уровня» как начало прохода и может клюнуть
			opp.bot:OnOpponentShot({ name = "DoubleLeg", def = Moves.Shots.DoubleLeg, t0 = t,
				contact = t + Moves.Shots.DoubleLeg.windup + Moves.Shots.DoubleLeg.shoot, feint = true })
			self:After(t + 0.12, function()
				if opp.bot and self.epoch == myEpoch then
					opp.bot:OnOpponentFake()
				end
			end)
		end
		self:After(t + 0.5, function()
			if self.epoch ~= myEpoch or self.state ~= "Neutral" then
				return
			end
			local d = opp.defense
			if d and d.t >= t - 0.1 then
				local B = Moves.Actions.Bit
				opp.defense = nil
				opp.busyUntil = math.max(opp.busyUntil, now() + B.busy)
				opp.lockUntil = math.max(opp.lockUntil, now() + B.lockMove)
				opp.bitUntil = now() + B.busy
				self:Drain(opp, 5)
				w.fakeOpening = now() + Moves.FakeOpening
				self:AddAdv(w, 14)
				self:Fx("FAKE — HE BIT!", w, "fake")
				if self.TutEvent then
					self:TutEvent("bit", w)
				end
			end
		end)
	end

	-- Смена прохода во время смены уровня (single -> double и т.п.)
	function Match:SwitchShot(w, opp, name, slot, t)
		if not self:Spend(w, "Switch") then
			return
		end
		w.shot = nil
		self:Fx("SWITCH → " .. Moves.Shots[name].label, w, "fake")
		self:StartShot(w, opp, name, slot, t, { free = true, scale = 0.6 })
	end

	function Match:StartDefense(w, name, slot, t)
		local d = Moves.Actions[name]
		self:Spend(w, name, true)
		self:SetGrip(w, nil)
		w.defense = { name = name, t = t, slot = slot, held = false }
		self:SetAction(w, name, t, d.busy, d.lockMove)
	end

	function Match:Whiff(w)
		local d = Moves.Actions.Whiff
		self:SetAction(w, "Whiff", now(), d.busy, d.lockMove)
	end

	-- Момент контакта: решаем исход
	function Match:ResolveShot(w, id)
		if w.actionId ~= id or not w.shot then
			return
		end
		local shot = w.shot
		w.shot = nil
		local opp = self:Other(w)
		if not opp or self.state ~= "Neutral" then
			w.busyUntil = now()
			w.lockUntil = now()
			return
		end
		local m = shot.def
		local dist = flatDist(w.root, opp.root)
		local drive = w.held[shot.slot] ~= nil
		local reach = m.reachOk + (drive and Moves.Drive.extraReach or 0)
		if dist > reach then
			self:Whiff(w)
			self:AddAdv(opp, 10)
			self:Fx("WHIFF", w, "miss")
			return
		end

		local best = bestDefense(m)
		local quality, timing = nil, nil
		local def = opp.defense
		if def and m.defense[def.name] then
			local win = m.defense[def.name]
			local scale = self:DefWindowScale(w, opp, shot)
			local early = win.late + (win.early - win.late) * scale
			local delta = shot.contact - def.t
			if delta >= win.late and delta <= early then
				quality = (delta >= win.perfect[1] and delta <= win.perfect[2]) and "perfect" or "good"
			elseif delta > early and (def.held or opp.held[def.slot]) then
				quality = "held"
			elseif delta > early and delta < early + 0.7 then
				timing = "EARLY"
			elseif delta < win.late and delta > -0.35 then
				timing = "LATE"
			end
		end

		local legAnchor = self:LegAnchor(w, opp)
		if quality == "perfect" and def.name == best then
			if self.TutEvent then
				self:TutEvent("defended", opp)
			end
			self:AddAdv(opp, 30)
			self:Fx(def.name == "Sprawl" and "PERFECT SPRAWL" or "PERFECT DOWNBLOCK", opp, "def")
			self:StartFront(opp, w, 0.66, legAnchor, "stuff")
			return
		end
		local start
		if quality == "perfect" then
			start = 0.3
		elseif quality == "good" then
			start = (def.name == best) and 0.33 or 0.45
		elseif quality == "held" then
			start = 0.42
		else
			start = 0.6
			local t = now()
			if t < opp.snappedUntil or (opp.bitUntil or 0) > t or opp.action == "Whiff" or opp.action == "Stunned"
				or opp.stamina < Config.Stamina.Gassed then
				start = 0.85
			end
		end
		if quality and self.TutEvent then
			self:TutEvent("defended", opp)
		end
		if quality then
			self:Fx(def.name == "Sprawl" and "SPRAWL" or "DOWNBLOCK", opp, "def")
		elseif timing then
			self:Fx(timing, opp, "timing")
		end
		if drive then
			start = start + Moves.Drive.startBonus
		end
		start = start + 0.1 * math.max(0, self:AdvFor(w)) / 100
		self:AddAdv(w, 15)
		self:Fx(m.label, w, "shot")
		self:StartLeg(w, opp, shot.name, math.clamp(start, 0.05, 0.95), legAnchor)
	end

	--------------------------------------------------------------------------------------
	-- Хендфайт
	--   HAND: захват шеи (collar tie) · с захватом — снэп вниз · чужой захват — сорвать
	--   HAND в момент, когда соперник тянется к шее, — отбив (parry);
	--   держи HAND после отбива — поймаешь запястье (wrist control: быстрый single, он не может тянуться)
	--   соперник держит запястье — держи HAND, чтобы вырвать руку
	--------------------------------------------------------------------------------------
	function Match:HandAction(w, opp, t)
		local H = Config.Hands
		local A = Moves.Actions
		w.lastAttempt = t

		if opp.action == "Reach" and opp.reachPending then
			local rel = t - opp.actionT0
			if rel >= H.ParryFrom and rel <= H.ParryTo then
				self:Spend(w, "Parry", true)
				opp.reachPending = false
				self:SetAction(w, "Parry", t, A.Parry.busy, 0)
				self:SetAction(opp, "Stunned", now(), A.Stunned.busy, A.Stunned.lockMove)
				self:AddAdv(w, H.AdvParry)
				self:Fx("PARRY", w, "hand")
				w.parryT = t
				return
			end
		end

		if opp.action == "Snap" and opp.snapPending then
			local rel = t - opp.actionT0
			if rel <= H.SnapTime then
				self:Spend(w, "Strip", true)
				opp.snapPending = false
				self:SetGrip(opp, nil)
				self:SetAction(w, "Clear", t, A.Clear.busy, 0)
				self:SetAction(opp, "Stunned", now(), A.Stunned.busy, A.Stunned.lockMove)
				self:AddAdv(w, H.AdvClear + 6)
				self:Fx("CLEARED", w, "hand")
				return
			end
		end

		if w.grip == "Collar" then
			if not self:Spend(w, "Snap") then
				return
			end
			local id = self:SetAction(w, "Snap", t, A.Snap.busy, A.Snap.lockMove)
			w.snapPending = true
			self:After(t + H.SnapTime, function()
				if w.actionId ~= id or not w.snapPending then
					return
				end
				w.snapPending = false
				if self.state ~= "Neutral" or w.grip ~= "Collar" then
					return
				end
				local o = self:Other(w)
				if not o or o.shot then
					return
				end
				-- шёл вперёд / уставший / оглушённый — снэп до захвата головы
				local toW = w.root.Position - o.root.Position
				toW = Vector3.new(toW.X, 0, toW.Z)
				local v = o.root.AssemblyLinearVelocity
				local forward = toW.Magnitude > 0.1 and Vector3.new(v.X, 0, v.Z):Dot(toW.Unit) > 2.5
				local weak = o.stamina < 35 or o.action == "Stunned" or (o.bitUntil or 0) > now()
				self:SetGrip(o, nil)
				o.defense = nil
				self:AddAdv(w, H.AdvSnap)
				if forward or weak or self:AdvFor(w) > 60 then
					self:Fx("SNAP DOWN!", w, "hand")
					self:StartFront(w, o, 0.58, self:FrontAnchorFrom(o, w), "snap")
					return
				end
				o.snappedUntil = now() + H.SnappedTime
				self:Drain(o, 4)
				self:SetAction(o, "Snapped", now(), A.Snapped.busy, A.Snapped.lockMove)
				self:Fx("SNAP", w, "hand")
			end)
			return
		end

		if opp.grip == "Collar" then
			self:Spend(w, "Strip", true)
			self:SetGrip(opp, nil)
			self:SetAction(w, "Clear", t, A.Clear.busy, 0)
			self:AddAdv(w, H.AdvClear)
			self:Fx("STRIP", w, "hand")
			return
		end

		if opp.grip == "Wrist" then
			-- вырываем руку: нужно подержать HAND
			w.pryT = t
			return
		end

		if not self:Spend(w, "Reach") then
			return
		end
		local id = self:SetAction(w, "Reach", t, A.Reach.busy, 0)
		w.reachPending = true
		self:After(t + H.ReachTime, function()
			if w.actionId ~= id or not w.reachPending then
				return
			end
			w.reachPending = false
			if self.state ~= "Neutral" then
				return
			end
			local o = self:Other(w)
			if not o or o.shot then
				return
			end
			if flatDist(w.root, o.root) <= H.TieRange + 0.4 then
				self:SetGrip(w, "Collar")
				self:AddAdv(w, H.AdvReach)
				self:Fx("COLLAR TIE", w, "hand")
			end
		end)
	end

	--------------------------------------------------------------------------------------
	-- Кадр нейтрали
	--------------------------------------------------------------------------------------
	function Match:NeutralUpdate(dt, t)
		local A, B = self:Both()
		local dist = flatDist(A.root, B.root)
		for _, w in ipairs({ A, B }) do
			local o = self:Other(w)
			-- захваты рвутся на дистанции
			if w.grip and dist > Config.Hands.TieBreakDistance then
				self:SetGrip(w, nil)
			elseif w.grip == "Collar" then
				self:AddAdv(w, Config.Hands.AdvTieHoldPerSec * dt)
			elseif w.grip == "Wrist" then
				self:AddAdv(w, Config.Hands.AdvTieHoldPerSec * 1.3 * dt)
				if not w.held.H then
					self:SetGrip(w, nil)
				end
			end
			-- отбил и держишь HAND -> запястье
			if w.parryT and w.held.H and t - w.parryT >= 0.16 then
				w.parryT = nil
				if not w.grip and dist <= Config.Hands.TieRange + 0.4 and not w.shot then
					self:SetGrip(w, "Wrist")
					if o.grip == "Collar" then
						self:SetGrip(o, nil)
					end
					self:Fx("WRIST CONTROL", w, "hand")
				end
			end
			-- вырываем руку из контроля запястья
			if w.pryT and w.held.H and t - w.pryT >= 0.4 then
				w.pryT = nil
				if o.grip == "Wrist" then
					self:SetGrip(o, nil)
					self:Spend(w, "Strip", true)
					self:SetAction(w, "Clear", t, Moves.Actions.Clear.busy, 0)
					self:AddAdv(w, Config.Hands.AdvClear)
					self:Fx("PRIED FREE", w, "hand")
				end
			end
			-- удерживаемая защита продлевается
			local d = w.defense
			if d then
				if w.held[d.slot] and t - d.t > 0.28 then
					d.held = true
					w.busyUntil = math.max(w.busyUntil, t + 0.14)
					w.lockUntil = math.max(w.lockUntil, t + 0.14)
				end
				if not w.held[d.slot] and t - d.t > 1.4 then
					w.defense = nil
				end
			end
		end

		-- выход за круг -> остановка и рестарт в центре
		if not A.shot and not B.shot then
			for _, w in ipairs({ A, B }) do
				if not self:InBounds(w.root.Position) then
					self:Stop("OOB", "OUT OF BOUNDS", Config.Scoring.ResetDelay, function()
						self:StartNeutral()
					end)
					return
				end
			end
		end

		-- пассивность в нейтрали: давно не атакуешь, а соперник атакует
		if self.running then
			local R = Config.Rules
			for _, w in ipairs({ A, B }) do
				local o = self:Other(w)
				if t - w.lastAttempt > R.StallNoAttempt and t - o.lastAttempt < R.StallNoAttempt * 0.6 then
					w.lastAttempt = t
					o.lastAttempt = t
					self:StallCall(w)
				end
			end
		end
	end
end

return Neutral
