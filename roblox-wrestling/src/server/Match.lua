--!nonstrict
-- Одна схватка на одном ковре. Сервер — единственный судья.
--
-- Схватка — это машина состояний (позиций):
--   Neutral  — стойка: хендфайт, проходы, финты, защиты (см. Neutral.lua)
--   Leg      — клинч за ноги после прохода: дожим против «таз назад» (см. Positions.lua)
--   Front    — захват головы (после спроула): заход за спину / голова вверх / повторный проход
--   Mat      — партер: верхний/нижний (выходы, перевороты, удержание, колыбель...)
--   Exposure — соперник на спине: ниар-фолл и туше
--   Trans    — связка-переход (тейкдаун, бросок, переворот), ввод не принимается
--   Stopped / Choice / Over — остановка судьёй, выбор позиции, конец схватки
--
-- Ввод от клиента: нажатие/отпускание одной из 6 кнопок-слотов (см. Context.lua)
-- с отметкой времени сервера (компенсация пинга).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Net = require(Shared:WaitForChild("Net"))
local Context = require(Shared:WaitForChild("Context"))

local CharacterFactory = require(script.Parent.CharacterFactory)
local BotAI = require(script.Parent.BotAI)
local Neutral = require(script.Parent.Neutral)
local Positions = require(script.Parent.Positions)
local Tutorial = require(script.Parent.Tutorial)
local SliderCtl = require(script.Parent.SliderCtl)

local EventRemote = Net.Get("Event")

local Match = {}
Match.__index = Match

local function now()
	return workspace:GetServerTimeNow()
end
Match.Now = now

local function flatDist(a, b)
	local d = a.Position - b.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude
end
Match.FlatDist = flatDist

local ACTIVE_STATES = { Neutral = true, Leg = true, Front = true, Mat = true, Exposure = true, Trans = true }

function Match.new(id, centerCF)
	local self = setmetatable({}, Match)
	self.id = id
	self.center = centerCF
	self.slots = { A = nil, B = nil }
	self.adv = 0 -- преимущество в руках с точки зрения угла A (-100..100)
	self.score = { A = 0, B = 0 }
	self.timers = {}
	self.botLevel = 1 -- новичок начинает с лёгкого бота
	self.pubT = 0
	self.state = "Stopped"
	self.st = {}
	self.epoch = 0
	self.period = 1
	self.clockLeft = Config.Rules.PeriodLength
	self.running = false
	self.overtime = false

	local root = ReplicatedStorage:FindFirstChild("Matches")
	if not root then
		root = Instance.new("Folder")
		root.Name = "Matches"
		root.Parent = ReplicatedStorage
	end
	local f = Instance.new("Folder")
	f.Name = "Mat" .. id
	f:SetAttribute("MatchId", id)
	f:SetAttribute("Center", centerCF.Position)
	f.Parent = root
	self.folder = f
	self:Publish(true)
	return self
end

------------------------------------------------------------------------------------------
-- Участники
------------------------------------------------------------------------------------------
function Match:Other(w)
	if w == self.slots.A then
		return self.slots.B
	end
	return self.slots.A
end

function Match:FreeCorner()
	if not self.slots.A then
		return "A"
	elseif not self.slots.B then
		return "B"
	end
	return nil
end

function Match:HumanCount()
	local n = 0
	for _, w in pairs(self.slots) do
		if w and not w.isBot then
			n = n + 1
		end
	end
	return n
end

function Match:BotWrestler()
	for _, w in pairs(self.slots) do
		if w and w.isBot then
			return w
		end
	end
	return nil
end

function Match:AddWrestler(model, player, isBot)
	local corner = self:FreeCorner()
	if not corner then
		return nil
	end
	local w = {
		match = self,
		corner = corner,
		model = model,
		root = model:WaitForChild("HumanoidRootPart"),
		hum = model:WaitForChild("Humanoid"),
		player = player,
		isBot = isBot,
		name = player and player.DisplayName or "Sparring Bot",
		busyUntil = 0,
		lockUntil = 0,
		action = nil,
		actionT0 = 0,
		actionId = 0,
		grip = nil,
		snappedUntil = 0,
		shot = nil,
		defense = nil,
		stamina = Config.Stamina.Max,
		spam = 0,
		lastSpend = -10,
		held = {},
		trigDone = {},
		lastAttempt = now(),
		stalls = 0,
		cd = 0,
		holdName = nil,
		stats = { TD = 0, E = 0, R = 0, NF = 0 },
	}
	self.slots[corner] = w
	model:SetAttribute("Wrestler", true)
	model:SetAttribute("Corner", corner)
	model:SetAttribute("MatchId", self.id)
	model:SetAttribute("DisplayName", w.name)
	model:SetAttribute("Skin", isBot and 3 or ((player.UserId % 4) + 1))
	model:SetAttribute("Tie", false)
	model:SetAttribute("Grip", "")
	model:SetAttribute("Hold", "")
	model:SetAttribute("Stamina", w.stamina)
	CollectionService:AddTag(model, "Wrestler")
	if isBot then
		w.bot = BotAI.new(w, self)
	end
	self:LinkOpponents()
	self:NewMatch()
	return w
end

function Match:RemoveWrestler(w)
	if not w then
		return
	end
	if self.slots[w.corner] == w then
		self.slots[w.corner] = nil
	end
	if w.isBot and w.model then
		w.model:Destroy()
	elseif w.model and w.model.Parent then
		CollectionService:RemoveTag(w.model, "Wrestler")
		w.model:SetAttribute("Wrestler", false)
		w.model:SetAttribute("MatchId", nil)
		w.model:SetAttribute("Hold", "")
		w.model:SetAttribute("Grip", "")
		local ov = w.model:FindFirstChild("Opponent")
		if ov then
			ov.Value = nil
		end
		if w.root and w.root.Parent then
			w.root.Anchored = false
		end
	end
	self.epoch = self.epoch + 1
	self.timers = {}
	self.state = "Stopped"
	self.st = {}
	self.running = false
	if self.tut then
		self.tut = nil
		self.folder:SetAttribute("TutStep", 0)
		self:Broadcast({ type = "Tut", step = 0 })
	end
	self:LinkOpponents()
	self.score = { A = 0, B = 0 }
	self.adv = 0
	self:Publish(true)
end

function Match:LinkOpponents()
	for _, corner in ipairs({ "A", "B" }) do
		local w = self.slots[corner]
		if w and w.model then
			local ov = w.model:FindFirstChild("Opponent")
			if not ov then
				ov = Instance.new("ObjectValue")
				ov.Name = "Opponent"
				ov.Parent = w.model
			end
			local o = self:Other(w)
			ov.Value = o and o.model or nil
		end
	end
	local A, B = self.slots.A, self.slots.B
	self.folder:SetAttribute("NameA", A and A.name or "")
	self.folder:SetAttribute("NameB", B and B.name or "")
	self.folder:SetAttribute("HasBot", self:BotWrestler() ~= nil)
end

function Match:SpawnBot()
	if self:BotWrestler() or not self:FreeCorner() then
		return
	end
	local model = CharacterFactory.Make("SparringBot")
	model.Parent = workspace
	pcall(function()
		model.PrimaryPart:SetNetworkOwner(nil)
	end)
	self:AddWrestler(model, nil, true)
end

function Match:RemoveBot()
	local b = self:BotWrestler()
	if b then
		self:RemoveWrestler(b)
	end
end

function Match:Both()
	return self.slots.A, self.slots.B
end

------------------------------------------------------------------------------------------
-- Вспомогательное
------------------------------------------------------------------------------------------
function Match:Broadcast(payload)
	payload.m = self.id
	EventRemote:FireAllClients(payload)
end

-- Всплывающая надпись + строка в ленте событий
function Match:Fx(text, w, kind)
	self:Broadcast({ type = "Fx", text = text, w = w and w.model or nil, kind = kind })
end

-- Жест/свисток судьи
function Match:Ref(g, w, extra)
	local p = { type = "Ref", g = g, c = w and w.corner or nil, t0 = now() }
	if extra then
		for k, v in pairs(extra) do
			p[k] = v
		end
	end
	self:Broadcast(p)
end

-- Таймер, привязанный к «эпохе»: после остановки/рестарта старые таймеры не сработают
function Match:After(t, fn, anyEpoch)
	local ep = self.epoch
	table.insert(self.timers, { time = t, fn = function()
		if anyEpoch or ep == self.epoch then
			fn()
		end
	end })
end

function Match:AdvFor(w)
	return (w.corner == "A") and self.adv or -self.adv
end

function Match:AddAdv(w, amount)
	local s = (w.corner == "A") and 1 or -1
	self.adv = math.clamp(self.adv + s * amount, -100, 100)
end

function Match:SetGrip(w, grip)
	w.grip = grip
	if w.model then
		w.model:SetAttribute("Grip", grip or "")
		w.model:SetAttribute("Tie", grip == "Collar")
	end
end

function Match:SetAction(w, name, t0, busy, lockMove, speed, extra)
	w.actionId = w.actionId + 1
	w.action = name
	w.actionT0 = t0
	w.busyUntil = t0 + busy
	w.lockUntil = t0 + (lockMove or 0)
	local p = { type = "Act", w = w.model, a = name, t0 = t0, speed = speed or 1, id = w.actionId }
	if extra then
		for k, v in pairs(extra) do
			p[k] = v
		end
	end
	self:Broadcast(p)
	local o = self:Other(w)
	if o and o.bot then
		o.bot:OnOpponentAction(name, t0)
	end
	return w.actionId
end

function Match:Reject(w, slot, why)
	if w.player then
		EventRemote:FireClient(w.player, { type = "Reject", slot = slot, why = why, m = self.id })
	end
end

function Match:Publish(force)
	local t = now()
	if not force and t - self.pubT < 0.08 then
		return
	end
	self.pubT = t
	local f = self.folder
	local st = self.st or {}
	f:SetAttribute("ScoreA", self.score.A)
	f:SetAttribute("ScoreB", self.score.B)
	f:SetAttribute("Adv", math.floor(self.adv + 0.5))
	f:SetAttribute("BotLevel", self.botLevel)
	f:SetAttribute("State", self.state)
	f:SetAttribute("O", st.o and st.o.corner or "")
	f:SetAttribute("Sub", st.sub or "")
	f:SetAttribute("Kind", st.kind or "")
	f:SetAttribute("Meter", math.floor((st.m or 0.5) * 1000 + 0.5) / 1000)
	f:SetAttribute("Seed", st.seed or 0)
	f:SetAttribute("NfT0", st.nfT0 or 0)
	f:SetAttribute("CradleUntil", st.cradleUntil or 0)
	f:SetAttribute("Period", self.period)
	f:SetAttribute("Overtime", self.overtime)
	f:SetAttribute("ClockLeft", math.max(0, self.clockLeft))
	f:SetAttribute("Running", self.running)
	f:SetAttribute("ClockStamp", t)
	f:SetAttribute("Chooser", self.chooser and self.chooser.corner or "")
	f:SetAttribute("StallA", self.slots.A and self.slots.A.stalls or 0)
	f:SetAttribute("StallB", self.slots.B and self.slots.B.stalls or 0)
	f:SetAttribute("Winner", self.winner or "")
	f:SetAttribute("Result", self.result or "")
	for _, w in pairs(self.slots) do
		if w and w.model then
			w.model:SetAttribute("Stamina", math.floor(w.stamina + 0.5))
			w.model:SetAttribute("Exhausted", w.exhausted == true)
		end
	end
end

function Match:Freeze(w, cf)
	local r = w.root
	r.Anchored = true
	r.AssemblyLinearVelocity = Vector3.zero
	r.CFrame = cf
	if w.hum then
		w.hum:Move(Vector3.zero)
	end
end

-- Поставить борца на «точку пола» groundCF (корень = над полом)
function Match:Place(w, groundCF)
	self:Freeze(w, groundCF * CFrame.new(0, Config.Character.GroundOffset, 0))
end

function Match:Ground(w)
	local p = w.root.Position
	local lv = w.root.CFrame.LookVector
	local f = Vector3.new(lv.X, 0, lv.Z)
	if f.Magnitude < 1e-3 then
		f = Vector3.new(0, 0, -1)
	end
	local g = Vector3.new(p.X, p.Y - Config.Character.GroundOffset, p.Z)
	return CFrame.lookAt(g, g + f.Unit)
end

function Match:Release(w)
	local r = w.root
	if not r or not r.Parent then
		return
	end
	r.Anchored = false
	pcall(function()
		if w.player then
			r:SetNetworkOwner(w.player)
		else
			r:SetNetworkOwner(nil)
		end
	end)
end

function Match:ClearNeutral(w)
	w.shot = nil
	w.defense = nil
	w.reachPending = false
	w.snapPending = false
	w.snappedUntil = 0
	w.action = nil
	w.actionId = w.actionId + 1
	w.fakeOpening = 0
	self:SetGrip(w, nil)
end

function Match:StartCF(corner)
	local off = Config.Mat.StartLineOffset
	local c = self.center.Position
	local mine = c + Vector3.new(0, 0, corner == "A" and off or -off)
	local other = c + Vector3.new(0, 0, corner == "A" and -off or off)
	return CFrame.lookAt(mine, other)
end

function Match:MatGround()
	return CFrame.new(self.center.Position)
end

function Match:InBounds(pos, extra)
	local limit = Config.Mat.CircleDiameter / 2 + Config.Mat.OutOfBoundsGrace + (extra or 0)
	local p = pos - self.center.Position
	return Vector3.new(p.X, 0, p.Z).Magnitude <= limit
end

------------------------------------------------------------------------------------------
-- Выносливость
------------------------------------------------------------------------------------------
-- Множитель силы от выносливости (0.45 .. 1)
function Match:Eff(w)
	return 0.45 + 0.55 * math.clamp(w.stamina / Config.Stamina.Max, 0, 1)
end

-- Потратить на действие. defensive=true — защиту можно сделать и уставшим (но слабее).
function Match:Spend(w, name, defensive)
	local S = Config.Stamina
	local base = S.Cost[name] or 5
	local cost = base * (1 + S.SpamCostMult * math.min(w.spam, S.SpamCap))
	if w.stamina < cost and not defensive then
		self:Gassed(w)
		return false
	end
	w.stamina = math.max(0, w.stamina - cost)
	w.spam = w.spam + 1
	-- мелочь (рука, финт, отбив) не останавливает восстановление — только настоящие приёмы
	if base >= S.SmallCost then
		w.lastSpend = now()
	end
	return true
end

-- «выдохся» — показываем не чаще раза в 2 секунды
function Match:Gassed(w)
	local t = now()
	if t - (w.gassedFx or -10) > 2 then
		w.gassedFx = t
		self:Fx("GASSED", w, "tired")
	end
end

function Match:Drain(w, amount)
	w.stamina = math.max(0, w.stamina - amount)
end

------------------------------------------------------------------------------------------
-- Ввод (нажатия и удержания слотов)
------------------------------------------------------------------------------------------
function Match:Stamp(stamp)
	local t0 = now()
	if type(stamp) == "number" and stamp == stamp then
		return math.clamp(stamp, t0 - Config.Net.MaxLagComp, t0)
	end
	return t0
end

local VALID_SLOT = { S = true, A = true, D = true, H = true }

function Match:HandleInput(w, kind, a, b)
	if kind == "BotLevel" then
		if type(a) == "number" then
			self.botLevel = math.clamp(math.floor(a), 1, 3)
			self:Publish(true)
		end
		return
	elseif kind == "Choose" then
		return self:Choose(w, a)
	elseif kind == "Push" then
		-- направление WASD/стика: a — вперёд(+)/назад(−), b — вбок (0..1)
		if type(a) == "number" and type(b) == "number" and a == a and b == b then
			local t = now()
			w.push = { f = math.clamp(a, -1, 1), s = math.clamp(math.abs(b), 0, 1), t = t }
			if w.push.s >= Config.Push.HoldAt then
				w.lastSide = t
			end
		end
		return
	elseif kind == "Tut" then
		if a == "skip" then
			self:TutStop(false)
		elseif a == "start" then
			self:TutStart(w)
		end
		return
	end
	if not VALID_SLOT[a] then
		return
	end
	local t = self:Stamp(b)
	-- ПРОБЕЛ (S): в стойке — свой слот (проход/спрол), в позициях — удержание D.
	-- Отпускание идёт в тот слот, куда ушло нажатие (позиция могла смениться, пока держал).
	if a == "S" then
		if kind == "P" then
			w.sMap = (self.state == "Neutral" or self.state == "Stopped") and "S" or "D"
			a = w.sMap
		else
			a = w.sMap or "S"
			if not w.held[a] then
				a = w.held.S and "S" or "D"
			end
		end
	end
	if kind == "P" then
		self:Press(w, a, t)
	elseif kind == "R" then
		self:ReleaseSlot(w, a, t)
	end
end

function Match:RoleOf(w)
	local st = self.st
	if st.o == w then
		return "o"
	elseif st.d == w then
		return "d"
	end
	return nil
end

function Match:SlotEntry(w, slot)
	local role = self:RoleOf(w)
	local st = self.st
	local ctx = Context.Get(self.state, role, { sub = st.sub, kind = st.kind, cradle = now() < (st.cradleUntil or 0) })
	return ctx[slot]
end

function Match:Press(w, slot, t)
	if w.held[slot] then
		return
	end
	w.held[slot] = t
	w.trigDone[slot] = nil
	local opp = self:Other(w)
	if not opp then
		return
	end
	if self.state == "Neutral" then
		self:NeutralPress(w, opp, slot, t)
	elseif self.state == "Leg" or self.state == "Front" or self.state == "Mat" or self.state == "Exposure" then
		local e = self:SlotEntry(w, slot)
		if e and e.a and e.hold then
			-- у кнопки и тап, и удержание: действие сработает на коротком тапе (при отпускании)
			w.tapEntry = w.tapEntry or {}
			w.tapEntry[slot] = e
		elseif e and e.a and not e.trig then
			self:BattleAction(w, e, t)
		elseif not e then
			self:Reject(w, slot)
		end
	end
end

function Match:ReleaseSlot(w, slot, t)
	if not w.held[slot] then
		return
	end
	local pressedAt = w.held[slot]
	w.held[slot] = nil
	w.trigDone[slot] = nil
	local te = w.tapEntry and w.tapEntry[slot]
	if te then
		w.tapEntry[slot] = nil
		local cur = ACTIVE_STATES[self.state] and self.state ~= "Neutral" and self:SlotEntry(w, slot)
		if cur and cur.a == te.a and t - pressedAt <= Context.TapMax then
			self:BattleAction(w, cur, t)
		end
	end
	if self.state == "Neutral" then
		local opp = self:Other(w)
		if opp then
			self:NeutralRelease(w, opp, slot, t)
		end
	end
end

-- Какое удержание сейчас активно у борца (по зажатым слотам и текущей позиции)
local HOLD_ORDER = { "D", "A", "H" }
-- Насколько борец давит WASD в «правильную» сторону для своей роли: −1 (обратно) .. 1
function Match:PushAlign(w, role)
	local p = w.push
	local P = Config.Push
	if not p or now() - p.t > P.Stale then
		return 0
	end
	local pref = P[self.state] and P[self.state][role]
	if pref == "F" then
		return p.f
	elseif pref == "B" then
		return -p.f
	elseif pref == "S" then
		return p.s
	end
	return 0
end

function Match:CurrentHold(w)
	-- выдохся до нуля: давить нечем, пока не отдышишься (иначе «залипание» на пустом баке)
	if w.exhausted then
		return nil
	end
	if self.state == "Neutral" then
		if w.defense and w.held[w.defense.slot] then
			return w.defense.name == "Sprawl" and "SprawlHold" or "BlockHold"
		end
		if w.grip == "Wrist" and w.held.H then
			return "Wrist"
		end
		if w.shot and w.held[w.shot.slot] then
			return "Drive"
		end
		return nil
	end
	if not ACTIVE_STATES[self.state] or self.state == "Trans" then
		return nil
	end
	for _, slot in ipairs(HOLD_ORDER) do
		-- ПРОБЕЛ, зажатый ещё в стойке (дожим прохода / спрол), продолжает работать удержанием
		if w.held[slot] or (slot == "D" and w.held.S) then
			local e = self:SlotEntry(w, slot)
			if e and e.hold then
				return e.hold
			end
		end
	end
	-- WASD в нужную сторону — то же удержание, что и Пробел
	local role = self:RoleOf(w)
	if role and self:PushAlign(w, role) >= Config.Push.HoldAt then
		local e = self:SlotEntry(w, "D")
		if e and e.hold then
			return e.hold
		end
	end
	return nil
end

------------------------------------------------------------------------------------------
-- Очки, остановки, периоды
------------------------------------------------------------------------------------------
local WHAT = { TD = "TAKEDOWN", E = "ESCAPE", R = "REVERSAL", NF = "NEAR FALL", P = "PENALTY" }

function Match:Award(w, pts, what)
	if pts <= 0 then
		return
	end
	self.score[w.corner] = self.score[w.corner] + pts
	if w.stats and w.stats[what] then
		w.stats[what] = w.stats[what] + 1
	end
	self:Fx((WHAT[what] or what) .. " +" .. pts, w, "score")
	self:Ref("Points", w, { pts = pts, what = what })
	self:Publish(true)
	if self.tut then
		self:TutEvent("award", w, what)
		return
	end
	-- овертайм: первое очко побеждает
	if self.overtime and self.score[w.corner] > self.score[self:Other(w).corner] then
		self:After(now() + 1.2, function()
			self:EndMatch(w, "SUDDEN VICTORY")
		end)
		return
	end
	-- техническое преимущество (если не идёт отсчёт ниар-фолла)
	local o = self:Other(w)
	if o and self.score[w.corner] - self.score[o.corner] >= Config.Scoring.TechFall and not self.st.nfT0 then
		self:After(now() + 1.2, function()
			self:EndMatch(w, "TECH FALL")
		end)
	end
end

function Match:SetHoldAttr(w, name)
	if w.holdName ~= name then
		w.holdName = name
		if w.model then
			w.model:SetAttribute("Hold", name or "")
		end
	end
end

-- Переключить позицию. st — таблица позиции. Рассылает клиентам событие Pos.
function Match:SetState(name, st, trans)
	self.state = name
	st = st or {}
	st.t0 = st.t0 or now()
	st.seed = st.seed or (math.random() * 6.28)
	self.st = st
	self:Broadcast({
		type = "Pos",
		state = name,
		o = st.o and st.o.model or nil,
		d = st.d and st.d.model or nil,
		sub = st.sub,
		kind = st.kind,
		anchor = st.anchor,
		t0 = st.t0,
		trans = trans,
	})
	for _, w in pairs(self.slots) do
		if w and w.bot then
			w.bot:OnState(name, st)
		end
	end
	self:Publish(true)
	self:SliderReset()
end

-- Остановить схватку (свисток), потом выполнить next
function Match:Stop(gesture, text, delay, nextFn)
	self.epoch = self.epoch + 1
	self.running = false
	local prevState = self.state
	self:FinishNearFall()
	self.state = "Stopped"
	self.st = { prev = prevState }
	self:Ref(gesture or "Stop", nil, { text = text })
	if text then
		self:Fx(text, nil, "info")
	end
	self:Broadcast({ type = "Pos", state = "Stopped", t0 = now() })
	self:Publish(true)
	for _, w in pairs(self.slots) do
		if w then
			self:SetHoldAttr(w, nil)
			w.held = {}
			if w.root and w.root.Parent then
				self:Freeze(w, w.root.CFrame)
			end
		end
	end
	self:After(now() + (delay or Config.Scoring.ResetDelay), function()
		if nextFn then
			nextFn()
		end
	end)
end

-- Рестарт в нейтрали со стартовых линий
function Match:StartNeutral()
	local A, B = self:Both()
	if not A or not B then
		return
	end
	self.epoch = self.epoch + 1
	self:Broadcast({ type = "Reset", t0 = now() })
	self:After(now() + 0.4, function()
		for corner, w in pairs(self.slots) do
			if w then
				self:ClearNeutral(w)
				self:Place(w, self:StartCF(corner))
				w.busyUntil = now() + 0.6
				w.lockUntil = now() + 0.6
				w.lastAttempt = now()
			end
		end
		self.state = "Stopped"
		self.st = { ready = "Neutral" }
		self:Broadcast({ type = "Neutral", ws = { A.model, B.model }, ready = true })
		self:Ref("Ready", nil)
		self:Publish(true)
		self:After(now() + 0.9, function()
			self:Ref("Start", nil)
			self:GoNeutral()
		end)
	end)
end

-- Сразу в нейтраль (без разведения) — после выхода, ухода из захвата головы и т.п.
function Match:GoNeutral(placeA, placeB)
	local A, B = self:Both()
	if placeA then
		self:Place(A, placeA)
	end
	if placeB then
		self:Place(B, placeB)
	end
	for _, w in ipairs({ A, B }) do
		self:ClearNeutral(w)
		w.busyUntil = now() + 0.15
		w.lockUntil = now() + 0.15
		w.lastAttempt = now()
		w.cd = 0
	end
	self:SetState("Neutral", {})
	self.running = true
	self:Broadcast({ type = "Neutral", ws = { A.model, B.model } })
	self:After(now() + 0.12, function()
		for _, w in ipairs({ A, B }) do
			self:Release(w)
		end
	end)
end

-- Рестарт в партере (позиция судьи): top — верхний
function Match:StartRefPosition(top)
	local bottom = self:Other(top)
	self.epoch = self.epoch + 1
	self:Broadcast({ type = "Reset", t0 = now() })
	self:After(now() + 0.4, function()
		for _, w in ipairs({ top, bottom }) do
			self:ClearNeutral(w)
		end
		local anchor = CFrame.new(self.center.Position) * CFrame.Angles(0, (math.random() < 0.5) and 0 or math.pi, 0)
		self:Place(bottom, anchor)
		self:Place(top, anchor * CFrame.new(Moves.MatOffset[1], 0, -Moves.MatOffset[2]))
		self.state = "Stopped"
		self.st = { ready = "Mat", o = top, d = bottom, anchor = anchor, sub = "Base" }
		self:Broadcast({ type = "Pos", state = "Mat", o = top.model, d = bottom.model, sub = "Base", anchor = anchor, t0 = now(), ready = true })
		self:Ref("ReadyMat", top)
		self:Publish(true)
		self:After(now() + 1.1, function()
			self:Ref("Start", nil)
			self:StartMat(top, bottom, anchor, "Base", 0.5)
			self.running = true
		end)
	end)
end

function Match:NewMatch()
	self.epoch = self.epoch + 1
	self.timers = {}
	self.score = { A = 0, B = 0 }
	self.adv = 0
	self.period = 1
	self.overtime = false
	self.clockLeft = Config.Rules.PeriodLength
	self.running = false
	self.winner = nil
	self.result = nil
	self.chooser = nil
	self.choiceP3 = nil
	for _, w in pairs(self.slots) do
		if w then
			w.stamina = Config.Stamina.Max
			w.exhausted = false
			w.push = nil
			w.stalls = 0
			w.spam = 0
			w.stats = { TD = 0, E = 0, R = 0, NF = 0 }
		end
	end
	self:Publish(true)
	if self.slots.A and self.slots.B then
		if self.intro and self.intro > 0 and not self.tut then
			-- представление борцов (карточки «VS» на клиенте), потом свисток
			local A, B = self.slots.A, self.slots.B
			self.state = "Stopped"
			self:Broadcast({ type = "Intro", a = A.model, b = B.model, dur = self.intro, mode = self.mode,
				loc = self.loc, t0 = now() })
			local ep = self.epoch
			self:After(now() + self.intro, function()
				if self.epoch == ep then
					self:StartNeutral()
				end
			end)
		else
			self:StartNeutral()
		end
	end
end

function Match:PeriodOver()
	if self.overtime then
		-- после овертайма при ничьей — ещё один
		if self.score.A == self.score.B then
			self:Stop("Period", "END OF OVERTIME", 2.0, function()
				self.clockLeft = Config.Rules.OvertimeLength
				self:StartNeutral()
			end)
		end
		return
	end
	if self.period >= Config.Rules.Periods then
		if self.score.A ~= self.score.B then
			local w = (self.score.A > self.score.B) and self.slots.A or self.slots.B
			self:Stop("Period", "END OF MATCH", 1.6, function()
				self:EndMatch(w, "DECISION")
			end)
		else
			self:Stop("Period", "TIED — SUDDEN VICTORY", 2.0, function()
				self.overtime = true
				self.clockLeft = Config.Rules.OvertimeLength
				self:StartNeutral()
			end)
		end
		return
	end
	self:Stop("Period", "END OF PERIOD " .. self.period, 1.8, function()
		self.period = self.period + 1
		self.clockLeft = Config.Rules.PeriodLength
		self:AskChoice()
	end)
end

-- Выбор позиции во 2-м/3-м периоде: TOP / BOTTOM / NEUTRAL / DEFER
function Match:AskChoice()
	local A, B = self:Both()
	local chooser
	if self.period == 2 then
		chooser = (math.random() < 0.5) and A or B
		self.firstChooser = chooser
	else
		chooser = self.choiceP3 or self:Other(self.firstChooser or A)
	end
	self.chooser = chooser
	self.epoch = self.epoch + 1
	self.state = "Choice"
	self.st = {}
	self:Broadcast({ type = "Choice", c = chooser.model, canDefer = (self.period == 2 and not self.deferred), t0 = now() })
	self:Fx((chooser.name or "?") .. " CHOOSES", chooser, "info")
	self:Publish(true)
	if chooser.bot then
		chooser.bot:OnChoice(self.period == 2)
	end
	self:After(now() + Config.Rules.ChoiceTimeout, function()
		if self.state == "Choice" and self.chooser == chooser then
			self:Choose(chooser, "Bottom")
		end
	end)
end

function Match:Choose(w, opt)
	if self.state ~= "Choice" or self.chooser ~= w then
		return
	end
	local other = self:Other(w)
	if opt == "Defer" and self.period == 2 and not self.deferred then
		self.deferred = true
		self.choiceP3 = w
		self:Fx("DEFER", w, "info")
		self.chooser = other
		self:Broadcast({ type = "Choice", c = other.model, canDefer = false, t0 = now() })
		self:Publish(true)
		if other.bot then
			other.bot:OnChoice(false)
		end
		local myEpoch = self.epoch
		self:After(now() + Config.Rules.ChoiceTimeout, function()
			if self.state == "Choice" and self.chooser == other and self.epoch == myEpoch then
				self:Choose(other, "Bottom")
			end
		end)
		return
	end
	if self.period == 2 and not self.deferred then
		self.choiceP3 = other
	end
	self.chooser = nil
	self:Fx(string.upper(opt), w, "info")
	self:Broadcast({ type = "Choice", c = nil })
	if opt == "Top" then
		self:StartRefPosition(w)
	elseif opt == "Bottom" then
		self:StartRefPosition(other)
	else
		self:StartNeutral()
	end
end

function Match:EndMatch(winner, how)
	if self.state == "Over" then
		return
	end
	if self.tut then
		-- в обучении матч не заканчивается (туше засчитывается как выполненный шаг)
		return self:TutEvent("fall", winner)
	end
	if how == "DECISION" then
		local o = self:Other(winner)
		if o and self.score[winner.corner] - self.score[o.corner] >= Config.Scoring.Major then
			how = "MAJOR"
		end
	end
	self.epoch = self.epoch + 1
	self.running = false
	self:FinishNearFall(true)
	self.state = "Over"
	self.winner = winner.corner
	self.result = how
	self.st = { o = winner, d = self:Other(winner) }
	self:Fx(string.upper(winner.name) .. " WINS · " .. how, winner, "win")
	-- оба к центру, судья поднимает руку победителя
	local c = CFrame.new(self.center.Position)
	local A, B = self:Both()
	self:Place(A, CFrame.lookAt(c.Position + Vector3.new(-1.6, 0, 0), c.Position + Vector3.new(-1.6, 0, -1)))
	self:Place(B, CFrame.lookAt(c.Position + Vector3.new(1.6, 0, 0), c.Position + Vector3.new(1.6, 0, -1)))
	for _, w in ipairs({ A, B }) do
		self:ClearNeutral(w)
		self:SetHoldAttr(w, nil)
		w.held = {}
	end
	self:Broadcast({ type = "Pos", state = "Over", o = winner.model, d = self:Other(winner).model, t0 = now() })
	self:Ref("Winner", winner, { how = how })
	self:Publish(true)
	if self.onEnd then
		-- мультиплеер: дальше решает Game (итоги, рейтинг, реванш или в лобби)
		local cb = self.onEnd
		task.spawn(function()
			local ok, err = pcall(cb, self, winner, how)
			if not ok then
				warn("[Match] onEnd error:", err)
			end
		end)
		return
	end
	self:After(now() + Config.Rules.NextMatchDelay, function()
		self:NewMatch()
	end)
end

-- Соперник ушёл / сдался посреди матча
function Match:Forfeit(loser)
	local winner = self:Other(loser)
	if not winner or self.state == "Over" then
		return
	end
	if self.tut then
		self.tut = nil
		self.folder:SetAttribute("TutStep", 0)
	end
	self:EndMatch(winner, "FORFEIT")
end

-- Ковёр свободен: убрать всех (бот удаляется), сбросить
function Match:Clear()
	for _, w in pairs(self.slots) do
		if w then
			self:RemoveWrestler(w)
		end
	end
	self.onEnd = nil
	self.mode = nil
	self.intro = nil
	self.folder:SetAttribute("Mode", "")
	self:Publish(true)
end

function Match:StallCall(w)
	if self.tut then
		return
	end
	w.stalls = w.stalls + 1
	local n = w.stalls
	local opp = self:Other(w)
	self:Ref("Stall", w, { n = n })
	if n >= 5 then
		self:Fx("STALLING — DISQUALIFIED", w, "info")
		self:After(now() + 1.5, function()
			self:EndMatch(opp, "DQ (STALLING)")
		end)
		return
	end
	local pts = Config.Rules.StallPenalty[n] or 2
	if pts == 0 then
		self:Fx("STALLING — WARNING", w, "info")
	else
		self:Fx("STALLING", w, "info")
		self:Award(opp, pts, "P")
	end
	self:Publish(true)
end

------------------------------------------------------------------------------------------
-- Кадр сервера
------------------------------------------------------------------------------------------
function Match:RunTimers()
	local t = now()
	local due = {}
	local i = 1
	while i <= #self.timers do
		local tm = self.timers[i]
		if t >= tm.time then
			table.remove(self.timers, i)
			table.insert(due, tm)
		else
			i = i + 1
		end
	end
	table.sort(due, function(a, b)
		return a.time < b.time
	end)
	for _, tm in ipairs(due) do
		local ok, err = pcall(tm.fn)
		if not ok then
			warn("[Match] timer error:", err)
		end
	end
end

function Match:UpdateStamina(dt, t)
	local S = Config.Stamina
	for _, w in pairs(self.slots) do
		if w then
			w.spam = math.max(0, w.spam - S.SpamDecay * dt)
			if not w.exhausted and w.stamina <= 1 then
				w.exhausted = true
				self:Gassed(w)
			elseif w.exhausted and w.stamina >= S.Recover then
				w.exhausted = false
			end
			local hold = self:CurrentHold(w)
			self:SetHoldAttr(w, hold)
			if hold then
				local d = (S.Hold[hold] or 5) * dt
				w.stamina = math.max(0, w.stamina - d)
				w.lastSpend = t
				local opp = self:Other(w)
				if opp and S.Pressure[hold] then
					opp.stamina = math.max(0, opp.stamina - S.Pressure[hold] * dt)
				end
			elseif w.exhausted or t - w.lastSpend > S.RegenDelay then
				local busy = (self.state == "Neutral") and (w.shot or t < w.busyUntil)
				if not busy then
					local rate = (self.state == "Neutral" or self.state == "Stopped" or self.state == "Choice" or self.state == "Over") and S.Regen or S.RegenMat
					-- снизу в партере, когда тебя «катают», силы восстанавливаются медленно
					if not w.exhausted and self.state == "Mat" and self.st.d == w and self.st.o and self:CurrentHold(self.st.o) then
						rate = S.RegenRidden
					end
					-- второе дыхание: из «ямы» выбираешься быстрее
					if w.stamina < S.SecondWind.Below then
						rate = rate * S.SecondWind.Mult
					end
					w.stamina = math.min(S.Max, w.stamina + rate * dt)
				end
			end
		end
	end
end

function Match:Update(dt)
	local t = now()
	self:RunTimers()
	local A, B = self:Both()
	if not A or not B then
		self:Publish(false)
		return
	end

	-- обучение: свои шаги, часы стоят
	if self.tut then
		self:TutUpdate(t)
	end

	-- часы
	if self.running and ACTIVE_STATES[self.state] and not self.tut then
		self.clockLeft = self.clockLeft - dt
		if self.clockLeft <= 0 then
			self.clockLeft = 0
			self.running = false
			self:PeriodOver()
		end
	end

	self:UpdateStamina(dt, t)

	if self.state == "Neutral" then
		self:NeutralUpdate(dt, t)
	elseif self.state == "Leg" or self.state == "Front" or self.state == "Mat" or self.state == "Exposure" then
		self:BattleUpdate(dt, t)
	end

	-- затухание преимущества в руках
	local decay = Config.Hands.AdvantageDecay * dt
	if math.abs(self.adv) <= decay then
		self.adv = 0
	else
		self.adv = self.adv - decay * math.sign(self.adv)
	end

	for _, w in pairs(self.slots) do
		if w and w.bot then
			local ok, err = pcall(w.bot.Update, w.bot, dt, t)
			if not ok then
				warn("[Bot] error:", err)
			end
		end
	end
	self:Publish(false)
end

Neutral.Install(Match)
Positions.Install(Match)
Tutorial.Install(Match)
SliderCtl.Install(Match)

return Match
