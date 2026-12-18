--!nonstrict
-- Спарринг-бот. Нажимает те же кнопки-слоты через тот же серверный код, что и игрок,
-- поэтому у него те же тайминги, удержания и та же выносливость.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Context = require(Shared:WaitForChild("Context"))
local Slider = require(Shared:WaitForChild("Slider"))

local BotAI = {}
BotAI.__index = BotAI

-- шаг обучения (если идёт): id из Tutorial.Steps
local function tutId(match)
	local tut = match.tut
	if not tut then
		return nil
	end
	local Tutorial = require(script.Parent.Tutorial)
	local s = Tutorial.Steps[tut.step]
	return s and s.id or "?"
end

-- react — задержка реакции; correct — выбирает правильную защиту; defendChance — вообще защищается;
-- hold — насколько грамотно держит нужные удержания; timing — бьёт в «окно» качания;
-- fake — доля финтов; drive — держит проход (дожим); aggro — как часто атакует в партере
local LEVELS = {
	{ react = 0.3, correct = 0.5, defendChance = 0.55, parry = 0.15, clear = 0.25, shotEvery = { 3.5, 6.0 },
		fake = 0.05, drive = 0.3, punish = 0.3, speed = 0.75, hold = 0.45, timing = 0.35, aggro = 0.35, bite = 0.6 },
	{ react = 0.2, correct = 0.75, defendChance = 0.75, parry = 0.35, clear = 0.5, shotEvery = { 2.4, 4.5 },
		fake = 0.15, drive = 0.6, punish = 0.6, speed = 0.9, hold = 0.7, timing = 0.6, aggro = 0.6, bite = 0.4 },
	{ react = 0.13, correct = 0.92, defendChance = 0.9, parry = 0.6, clear = 0.75, shotEvery = { 1.8, 3.6 },
		fake = 0.3, drive = 0.85, punish = 0.85, speed = 1.0, hold = 0.9, timing = 0.85, aggro = 0.8, bite = 0.2 },
}

local function rnd(a, b)
	return a + math.random() * (b - a)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

function BotAI.new(w, match)
	local self = setmetatable({}, BotAI)
	self.w = w
	self.match = match
	self.vel = Vector3.zero
	self.yaw = 0
	self.nextShot = 0
	self.nextHand = 0
	self.nextThink = 0
	self.wantDist = 4.5
	self.circle = 1
	self.pending = {} -- { t, slot, down }
	self.holding = {}
	self.nextBattle = 0
	return self
end

function BotAI:Level()
	return LEVELS[self.match.botLevel] or LEVELS[2]
end

-- запланировать нажатие (и отпускание через dur, если dur задан)
function BotAI:Tap(at, slot, dur)
	table.insert(self.pending, { t = at, slot = slot, down = true })
	table.insert(self.pending, { t = at + (dur or 0.06), slot = slot, down = false })
end

function BotAI:SetHold(slot, on, t)
	local w, m = self.w, self.match
	if on and not w.held[slot] then
		m:Press(w, slot, t)
	elseif not on and w.held[slot] then
		m:ReleaseSlot(w, slot, t)
	end
end

function BotAI:ReleaseAll(t)
	for slot in pairs(self.w.held) do
		self.match:ReleaseSlot(self.w, slot, t)
	end
end

------------------------------------------------------------------------------------------
-- Реакции на соперника
------------------------------------------------------------------------------------------
function BotAI:OnOpponentShot(shot)
	local L = self:Level()
	local tid = tutId(self.match)
	if tid then
		-- в обучении защищается только на шаге «финт» (чтобы «клюнуть»)
		if tid == "fake" and shot.feint then
			self:Tap(shot.t0 + 0.18, "D", 0.3)
		end
		return
	end
	local m = shot.def
	if math.random() > L.defendChance then
		return
	end
	local best, size = nil, -1
	for name, win in pairs(m.defense) do
		if win.early - win.late > size then
			best, size = name, win.early - win.late
		end
	end
	-- защиту сервер подберёт сам (как у игрока); у бота решает только тайминг
	local win = m.defense[best]
	local center = (win.perfect[1] + win.perfect[2]) / 2
	local jitter = (1 - L.correct) * 0.22
	local pressAt = shot.contact - center + rnd(-jitter, jitter)
	pressAt = math.max(pressAt, shot.t0 + L.react)
	local slot = "D"
	-- сильный бот держит защиту, если проход «дожимают»
	self:Tap(pressAt, slot, math.random() < L.hold and 0.9 or 0.08)
end

function BotAI:OnOpponentFake()
	-- финт: отменяем запланированную защиту, если ещё не нажали (сильный бот не «покупается»)
	local L = self:Level()
	if tutId(self.match) then
		return
	end
	if math.random() > L.bite then
		local keep = {}
		for _, p in ipairs(self.pending) do
			if p.slot ~= "D" then
				table.insert(keep, p)
			end
		end
		self.pending = keep
		self:ReleaseAll(self.match.Now())
	end
end

function BotAI:OnOpponentAction(name, t0)
	local L = self:Level()
	if tutId(self.match) then
		return
	end
	local w = self.w
	local H = Config.Hands
	if name == "Reach" and math.random() < L.parry then
		local at = t0 + math.max(L.react * 0.6, H.ParryFrom + 0.02)
		if at - t0 <= H.ParryTo then
			-- сильный бот после отбива держит HAND -> ловит запястье
			self:Tap(at, "H", math.random() < L.hold * 0.6 and 1.6 or 0.06)
		end
	elseif name == "Snap" and w.grip == nil and math.random() < L.clear then
		local at = t0 + L.react
		if at - t0 <= H.SnapTime then
			self:Tap(at, "H")
		end
	end
end

function BotAI:OnState(state, st)
	self.pending = {}
	local t = self.match.Now()
	self.nextBattle = t + self:Level().react + rnd(0.05, 0.3)
	self.battleHold = nil
	-- при смене позиции перехватываем удержания под новую позицию
	self:ReleaseAll(t)
	if state == "Neutral" then
		local L = self:Level()
		self.nextShot = math.max(self.nextShot, t + rnd(1.0, 1.8) + L.shotEvery[1] * 0.3)
		self.nextHand = math.max(self.nextHand, t + rnd(0.4, 1.0))
	end
end

function BotAI:OnChoice(canDefer)
	local m = self.match
	local w = self.w
	task.delay(1.2, function()
		local r = math.random()
		local opt = "Bottom"
		if canDefer and r < 0.2 then
			opt = "Defer"
		elseif r < 0.6 then
			opt = "Bottom"
		elseif r < 0.8 then
			opt = "Top"
		else
			opt = "Neutral"
		end
		m:Choose(w, opt)
	end)
end

function BotAI:PickShot(dist)
	local options = {}
	for name, m in pairs(Moves.Shots) do
		if dist >= m.range[1] and dist <= m.range[2] - 1.2 then
			table.insert(options, name)
		end
	end
	if #options == 0 then
		return nil
	end
	if self.w.grip == "Wrist" then
		return "SingleLeg"
	end
	return options[math.random(#options)]
end

------------------------------------------------------------------------------------------
-- Позиционная борьба: держим нужное, бьём в окна
------------------------------------------------------------------------------------------
function BotAI:Battle(t)
	if tutId(self.match) then
		-- в обучении бот в позициях не сопротивляется
		self:ReleaseAll(self.match.Now())
		return
	end
	local m, w = self.match, self.w
	local L = self:Level()
	local st = m.st
	local role = m:RoleOf(w)
	if not role then
		return
	end
	local ctx = Context.Get(m.state, role, { sub = st.sub, kind = st.kind })
	-- какое удержание нужно
	local holdSlot, tapSlots = nil, {}
	for slot, e in pairs(ctx) do
		if e.hold then
			holdSlot = slot
		end
		if e.a and not e.trig then
			tapSlots[e.a] = slot
		end
	end
	-- держать или «отдохнуть» (если выдохся)
	if t >= self.nextBattle then
		self.nextBattle = t + rnd(0.25, 0.55)
		local want = holdSlot ~= nil and math.random() < L.hold and (w.stamina > 30 or (w.stamina > 8 and math.random() < 0.5))
		if holdSlot then
			self:SetHold(holdSlot, want, t)
		end
		-- ползунок: когда бегунок войдёт в мою зону — туда и целимся (чем выше уровень, тем точнее)
		local spec = Slider.At(st.sl, st.slPrev, t + L.react)
		local aimAt = nil
		local ttz = spec and Slider.TimeToZone(spec, t + L.react, role, 0.9)
		if ttz then
			local t0 = t + L.react + ttz
			local tx = t0
			while tx < t0 + 0.8 and Slider.Hit(spec, tx, role) do
				tx = tx + 0.02
			end
			local err = (1 - L.timing) * (math.random() * 2 - 1) * 0.6
			aimAt = t0 + (tx - t0) * math.clamp(0.5 + err, 0.0, 1.0) + (math.random() * 2 - 1) * (1 - L.timing) * 0.07
		end
		local timed = aimAt ~= nil and math.random() < L.timing
		local function tap(a)
			local slot = tapSlots[a]
			local cost = Config.Stamina.Cost[a == "Switch" and "Switch_" or a] or 5
			if slot and w.stamina > cost * 1.3 then
				local at = (timed and aimAt) or t
				self:Tap(at, slot)
				self.nextBattle = math.max(self.nextBattle, at + 0.15)
				return true
			end
			return false
		end
		local S = m.state
		if S == "Leg" then
			if role == "o" and timed and math.random() < 0.6 then
				local chains = {}
				for a, slot in pairs(tapSlots) do
					if a == "Chain" then
						table.insert(chains, slot)
					end
				end
				for slot, e in pairs(ctx) do
					if e.a == "Chain" then
						table.insert(chains, slot)
					end
				end
				if #chains > 0 then
					self:Tap(aimAt or t, chains[math.random(#chains)])
					self.nextBattle = math.max(self.nextBattle, (aimAt or t) + 0.15)
				end
			elseif role == "d" and timed and math.random() < 0.7 then
				tap("Whizzer")
			end
		elseif S == "Front" then
			if role == "o" then
				if (st.m >= Config.Battle.Front.SpinMin and timed) or st.m > 0.8 then
					tap("SpinBehind")
				end
			else
				if timed and st.m < 0.65 and math.random() < 0.5 then
					tap("ReShot")
				elseif math.random() < 0.3 then
					tap("ClearHead")
				end
			end
		elseif S == "Mat" then
			local sub = st.sub
			if role == "d" then
				if math.random() < L.aggro * 0.55 then
					if sub == "Base" then
						local r = math.random()
						if st.m > 0.6 then
							tap("HandControl")
						elseif r < 0.45 then
							tap("StandUp")
						elseif r < 0.7 then
							tap("SitOut")
						elseif r < 0.85 and timed then
							tap("Switch")
						elseif r < 0.95 then
							tap("HandControl")
						else
							tap("Granby")
						end
					elseif sub == "Up" then
						if st.m < 0.45 then
							tap("CutHands")
						end
					elseif sub == "Sit" then
						if st.m < 0.5 then
							tap("TurnIn")
						elseif timed then
							tap("Switch")
						else
							tap("HandControl")
						end
					elseif sub == "Flat" and math.random() < 0.3 then
						tap("HandControl")
					end
				end
			else
				if t < (st.cradleUntil or 0) and math.random() < L.timing then
					tap("Cradle")
				elseif math.random() < L.aggro * 0.45 then
					if sub == "Base" then
						if st.m >= 0.45 or timed then
							tap("Breakdown")
						end
					elseif sub == "Flat" then
						if st.m >= 0.55 then
							tap("HalfNelson")
						end
					elseif sub == "Up" then
						if st.m >= 0.4 then
							tap("MatReturn")
						end
					elseif sub == "Sit" then
						tap("Breakdown")
					end
				end
			end
		elseif S == "Exposure" then
			if role == "d" and timed then
				tap("HipHeist")
			end
		end
	end
end

------------------------------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------------------------------
function BotAI:Update(dt, t)
	local w, match = self.w, self.match
	local root, hum = w.root, w.hum
	if not root or not root.Parent then
		return
	end
	-- запланированные нажатия
	if #self.pending > 0 then
		table.sort(self.pending, function(a, b)
			return a.t < b.t
		end)
		while self.pending[1] and self.pending[1].t <= t do
			local p = table.remove(self.pending, 1)
			if p.down then
				if w.held[p.slot] then
					-- кнопку держали: короткий «перехват» для тапа
					match:ReleaseSlot(w, p.slot, p.t)
				end
				match:Press(w, p.slot, p.t)
			else
				match:ReleaseSlot(w, p.slot, p.t)
			end
		end
	end

	local S = match.state
	if S == "Leg" or S == "Front" or S == "Mat" or S == "Exposure" then
		self:Battle(t)
	end
	if S ~= "Neutral" or root.Anchored then
		local lv = root.CFrame.LookVector
		self.yaw = math.atan2(-lv.X, -lv.Z)
		self.vel = Vector3.zero
		hum:Move(Vector3.zero)
		return
	end

	local opp = match:Other(w)
	if not opp or not opp.root then
		hum:Move(Vector3.zero)
		return
	end
	local L = self:Level()
	local pos = root.Position
	local to = flat(opp.root.Position - pos)
	local dist = to.Magnitude
	local dir = dist > 0.01 and to.Unit or flat(root.CFrame.LookVector).Unit
	local right = dir:Cross(Vector3.yAxis)

	if not w.shot or (t - w.shot.t0) < w.shot.windup then
		local targetYaw = math.atan2(-dir.X, -dir.Z)
		local d = (targetYaw - self.yaw + math.pi) % (2 * math.pi) - math.pi
		self.yaw = self.yaw + d * math.min(1, dt * Config.Move.TurnRate)
	end
	root.CFrame = CFrame.new(pos) * CFrame.Angles(0, self.yaw, 0)
	local fwd = root.CFrame.LookVector

	local desired = Vector3.zero
	if w.shot then
		local m = w.shot.def
		local rel = t - w.shot.t0
		if rel < w.shot.windup then
			desired = fwd * m.windupStep
		elseif t < w.shot.contact then
			local remain = math.max(0, dist - m.contactDist)
			desired = fwd * math.clamp(remain / math.max(0.03, w.shot.contact - t), 0, 26)
		end
		self.vel = desired
	elseif t < w.lockUntil then
		self.vel = Vector3.zero
		if w.action == "Sprawl" and t - w.actionT0 < 0.15 then
			self.vel = -fwd * 6
		end
	else
		if t >= self.nextThink then
			self.nextThink = t + rnd(0.6, 1.6)
			self.wantDist = rnd(3.9, 5.6)
			if math.random() < 0.35 then
				self.circle = -self.circle
			end
			if math.random() < 0.2 then
				self.circle = 0
			end
		end
		local radial = math.clamp((dist - self.wantDist) * 2.2, -1, 1)
		desired = dir * radial * 5.5 + right * self.circle * 3.2
		local fromCenter = flat(pos - match.center.Position)
		if fromCenter.Magnitude > Config.Mat.CircleDiameter / 2 - 3 then
			desired = desired - fromCenter.Unit * 6
		end
		desired = desired * L.speed * (0.8 + 0.2 * w.stamina / 100)
		local a = (desired.Magnitude > self.vel.Magnitude) and Config.Move.Accel or Config.Move.Decel
		local diff = desired - self.vel
		local step = a * dt
		if diff.Magnitude <= step then
			self.vel = desired
		else
			self.vel = self.vel + diff.Unit * step
		end
		local tied = (w.grip ~= nil) or (opp.grip ~= nil)
		local minSep = tied and Config.Move.TieSeparation or Config.Move.MinSeparation
		if dist < minSep and not opp.shot then
			self.vel = self.vel - dir * (minSep - dist) * 10
		end

		local tid = tutId(match)
		if tid then
			-- обучение: стоит на месте, а на шаге «защита» медленно проходит
			if tid == "move" or tid == "tie" or tid == "shoot" then
				self.vel = Vector3.zero
			end
			if tid == "defend" and t >= w.busyUntil and not opp.shot and t >= self.nextShot then
				if dist > 3 and dist < 6.5 then
					self:Tap(t, "S", 0.08)
					self.nextShot = t + Config.Tutorial.BotShotEvery
				end
			end
		-- решения
		elseif t >= w.busyUntil and not opp.shot and w.stamina > Config.Stamina.Gassed + 6 then
			local oppVulnerable = (opp.action == "Whiff" or opp.action == "Stunned" or opp.action == "Snapped"
				or (opp.bitUntil or 0) > t) and t < opp.busyUntil - 0.15
			local function shoot(s)
				local slot = "S"
				-- финт: тап, потом ещё раз та же кнопка во время смены уровня
				if math.random() < L.fake then
					self:Tap(t, slot, 0.05)
					self:Tap(t + 0.07, slot, 0.05)
				else
					local drive = math.random() < L.drive
					self:Tap(t, slot, drive and 0.9 or 0.08)
				end
			end
			if oppVulnerable and math.random() < L.punish * dt * 6 then
				local s = self:PickShot(dist)
				if s then
					shoot(s)
					self.nextShot = t + rnd(L.shotEvery[1], L.shotEvery[2])
				end
			elseif t >= self.nextShot then
				local s = self:PickShot(dist)
				if s then
					shoot(s)
				end
				self.nextShot = t + rnd(L.shotEvery[1], L.shotEvery[2]) * (s and 1 or 0.3)
			elseif dist < Config.Hands.TieRange and t >= self.nextHand then
				self.nextHand = t + rnd(0.7, 2.0)
				if opp.grip == "Collar" and math.random() < L.clear then
					self:Tap(t, "H")
				elseif opp.grip == "Wrist" and math.random() < L.clear then
					self:Tap(t, "H", 0.5)
				elseif w.grip == "Collar" and math.random() < 0.55 then
					self:Tap(t, "H")
				elseif not w.grip and not opp.grip and math.random() < 0.6 then
					self:Tap(t, "H")
				end
			end
		end
	end

	local speed = self.vel.Magnitude
	if speed > 0.05 then
		hum.WalkSpeed = speed
		hum:Move(self.vel.Unit)
	else
		hum:Move(Vector3.zero)
	end
end

return BotAI
