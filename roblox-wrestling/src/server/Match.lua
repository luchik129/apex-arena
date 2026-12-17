--!nonstrict
-- Логика одной схватки на одном ковре (сервер — единственный судья).
-- Нейтральная стойка: хендфайт, проходы (single / double / high crotch), защиты (спрол / даунблок).
-- Исход прохода решается в момент контакта по окнам тайминга из Moves.lua.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Net = require(Shared:WaitForChild("Net"))

local CharacterFactory = require(script.Parent.CharacterFactory)
local BotAI = require(script.Parent.BotAI)

local EventRemote = Net.Get("Event")

local Match = {}
Match.__index = Match

local function now()
	return workspace:GetServerTimeNow()
end

local function flatDist(a, b)
	local d = a.Position - b.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

function Match.new(id, centerCF)
	local self = setmetatable({}, Match)
	self.id = id
	self.center = centerCF
	self.slots = { A = nil, B = nil }
	self.adv = 0 -- преимущество в руках с точки зрения угла A (-100..100)
	self.score = { A = 0, B = 0 }
	self.seq = nil
	self.timers = {}
	self.resetting = false
	self.botLevel = 2
	self.pubT = 0

	local root = ReplicatedStorage:FindFirstChild("Matches")
	if not root then
		root = Instance.new("Folder")
		root.Name = "Matches"
		root.Parent = ReplicatedStorage
	end
	local f = Instance.new("Folder")
	f.Name = "Mat" .. id
	f:SetAttribute("MatchId", id)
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
		tie = false,
		snappedUntil = 0,
		shot = nil,
		defense = nil,
	}
	self.slots[corner] = w
	model:SetAttribute("Wrestler", true)
	model:SetAttribute("Corner", corner)
	model:SetAttribute("MatchId", self.id)
	model:SetAttribute("DisplayName", w.name)
	model:SetAttribute("Skin", isBot and 3 or ((player.UserId % 4) + 1))
	model:SetAttribute("Tie", false)
	CollectionService:AddTag(model, "Wrestler")
	if isBot then
		w.bot = BotAI.new(w, self)
	end
	self:LinkOpponents()
	self.score = { A = 0, B = 0 }
	self.adv = 0
	self:Publish(true)
	self:Reset(nil, true)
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
	end
	self.seq = nil
	self.resetting = false
	self.timers = {}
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
	model.PrimaryPart:SetNetworkOwner(nil)
	self:AddWrestler(model, nil, true)
end

function Match:RemoveBot()
	local b = self:BotWrestler()
	if b then
		self:RemoveWrestler(b)
	end
end

------------------------------------------------------------------------------------------
-- Вспомогательное
------------------------------------------------------------------------------------------
function Match:Broadcast(payload)
	payload.m = self.id
	EventRemote:FireAllClients(payload)
end

function Match:Fx(text, w, kind)
	self:Broadcast({ type = "Fx", text = text, w = w and w.model or nil, kind = kind })
end

function Match:After(t, fn)
	table.insert(self.timers, { time = t, fn = fn })
end

function Match:AdvFor(w)
	return (w.corner == "A") and self.adv or -self.adv
end

function Match:AddAdv(w, amount)
	local s = (w.corner == "A") and 1 or -1
	self.adv = math.clamp(self.adv + s * amount, -100, 100)
end

function Match:SetTie(w, value)
	w.tie = value
	if w.model then
		w.model:SetAttribute("Tie", value)
	end
end

function Match:SetAction(w, name, t0, busy, lockMove, speed)
	w.actionId = w.actionId + 1
	w.action = name
	w.actionT0 = t0
	w.busyUntil = t0 + busy
	w.lockUntil = t0 + (lockMove or 0)
	self:Broadcast({ type = "Act", w = w.model, a = name, t0 = t0, speed = speed or 1, id = w.actionId })
	if w.bot == nil then
		local o = self:Other(w)
		if o and o.bot then
			o.bot:OnOpponentAction(name, t0)
		end
	end
	return w.actionId
end

function Match:Reject(w, a)
	if w.player then
		EventRemote:FireClient(w.player, { type = "Reject", a = a, m = self.id })
	end
end

function Match:Publish(force)
	local t = now()
	if not force and t - self.pubT < 0.1 then
		return
	end
	self.pubT = t
	local f = self.folder
	f:SetAttribute("ScoreA", self.score.A)
	f:SetAttribute("ScoreB", self.score.B)
	f:SetAttribute("Adv", math.floor(self.adv + 0.5))
	f:SetAttribute("BotLevel", self.botLevel)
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

function Match:ClearState(w)
	w.shot = nil
	w.defense = nil
	w.reachPending = false
	w.snapPending = false
	w.snappedUntil = 0
	w.action = nil
	w.actionId = w.actionId + 1
	self:SetTie(w, false)
end

function Match:StartCF(corner)
	local g = Config.Character.GroundOffset
	local off = Config.Mat.StartLineOffset
	local c = self.center.Position + Vector3.new(0, g, 0)
	local mine = c + Vector3.new(0, 0, corner == "A" and off or -off)
	local other = c + Vector3.new(0, 0, corner == "A" and -off or off)
	return CFrame.lookAt(mine, other)
end

-- Развести борцов на стартовые линии (после тейкдауна, выхода за ковёр и т.п.)
function Match:Reset(text, instant)
	if self.resetting and not instant then
		return
	end
	self.resetting = true
	local t = now()
	self:Broadcast({ type = "Reset", t0 = t, text = text })
	local myEpoch = (self.resetEpoch or 0) + 1
	self.resetEpoch = myEpoch
	self:After(t + (instant and 0.05 or 0.45), function()
		if self.resetEpoch ~= myEpoch then
			return
		end
		self.seq = nil
		local ws = {}
		for corner, w in pairs(self.slots) do
			if w then
				self:ClearState(w)
				w.busyUntil = now() + 0.3
				w.lockUntil = now() + 0.3
				self:Freeze(w, self:StartCF(corner))
				table.insert(ws, w.model)
			end
		end
		self:Broadcast({ type = "Neutral", ws = ws })
		self:After(now() + 0.15, function()
			for _, w in pairs(self.slots) do
				if w then
					self:Release(w)
				end
			end
		end)
		self:After(now() + 0.35, function()
			if self.resetEpoch == myEpoch then
				self.resetting = false
			end
		end)
	end)
end

function Match:AddScore(w, pts)
	self.score[w.corner] = self.score[w.corner] + pts
	self:Publish(true)
end

------------------------------------------------------------------------------------------
-- Ввод
------------------------------------------------------------------------------------------
function Match:HandleInput(w, a, stamp)
	local t0 = now()
	local t = t0
	if type(stamp) == "number" and stamp == stamp then
		t = math.clamp(stamp, t0 - Config.Net.MaxLagComp, t0)
	end
	if a == "BotLevel" then
		if type(stamp) == "number" then
			self.botLevel = math.clamp(math.floor(stamp), 1, 3)
			self:Publish(true)
		end
		return
	end
	local opp = self:Other(w)
	if not opp then
		return self:Reject(w, a)
	end
	if self.seq then
		if a == "Hand" then
			self:TryGoBehind(w, t)
		end
		return
	end
	if self.resetting then
		return self:Reject(w, a)
	end
	if t < w.busyUntil - Config.Net.BusyTolerance then
		return self:Reject(w, a)
	end
	if Moves.Shots[a] then
		self:StartShot(w, opp, a, t)
	elseif a == "Sprawl" or a == "Downblock" then
		self:StartDefense(w, a, t)
	elseif a == "Hand" then
		self:HandAction(w, opp, t)
	else
		self:Reject(w, a)
	end
end

------------------------------------------------------------------------------------------
-- Проходы и защиты
------------------------------------------------------------------------------------------
function Match:StartShot(w, opp, name, t)
	local m = Moves.Shots[name]
	local scale = 1 - Config.Hands.WindupBonusAtMax * math.max(0, self:AdvFor(w)) / 100
	if name == "HighCrotch" and w.tie and m.tieWindupScale then
		scale = scale * m.tieWindupScale
	end
	local windup = m.windup * scale
	local contact = t + windup + m.shoot
	local speed = (m.windup + m.shoot) / (windup + m.shoot)
	self:SetTie(w, false)
	w.defense = nil
	w.reachPending = false
	w.snapPending = false
	local id = self:SetAction(w, name, t, windup + m.shoot + 2, windup + m.shoot + 2, speed)
	w.shot = { name = name, t0 = t, windup = windup, contact = contact, id = id, def = m }
	self:After(contact + Config.Net.ResolveGrace, function()
		self:ResolveShot(w, id)
	end)
	if opp.bot then
		opp.bot:OnOpponentShot(w.shot)
	end
end

function Match:StartDefense(w, name, t)
	local d = Moves.Actions[name]
	self:SetTie(w, false)
	w.defense = { name = name, t = t }
	self:SetAction(w, name, t, d.busy, d.lockMove)
end

function Match:Whiff(w)
	local d = Moves.Actions.Whiff
	self:SetAction(w, "Whiff", now(), d.busy, d.lockMove)
end

function Match:ResolveShot(w, id)
	if w.actionId ~= id or not w.shot then
		return
	end
	local shot = w.shot
	w.shot = nil
	local opp = self:Other(w)
	if not opp or self.seq or self.resetting then
		w.busyUntil = now()
		w.lockUntil = now()
		return
	end
	local m = shot.def
	local dist = flatDist(w.root, opp.root)
	if dist > m.reachOk then
		self:Whiff(w)
		self:AddAdv(opp, 10)
		self:Fx("WHIFF", w, "miss")
		return
	end

	local result, perfect, timing = nil, false, nil
	local def = opp.defense
	if def and m.defense[def.name] then
		local win = m.defense[def.name]
		local scale = 1 - Config.Hands.DefenseWindowPenaltyAtMax * math.max(0, self:AdvFor(w)) / 100
		if shot.contact < opp.snappedUntil then
			scale = scale * (1 - Config.Hands.SnappedDefensePenalty)
		end
		local early = win.late + (win.early - win.late) * scale
		local delta = shot.contact - def.t
		if delta >= win.late and delta <= early then
			result = def.name
			perfect = delta >= win.perfect[1] and delta <= win.perfect[2]
		elseif delta > early and delta < early + 0.6 then
			timing = "EARLY"
		elseif delta < win.late and delta > -0.3 then
			timing = "LATE"
		end
	end

	if result == "Sprawl" then
		self:AddAdv(opp, perfect and 30 or 18)
		self:Fx(perfect and "PERFECT SPRAWL" or "SPRAWL", opp, "def")
		self:StartSeq("Stuffed_Sprawl", w, opp)
	elseif result == "Downblock" then
		self:AddAdv(opp, perfect and 26 or 15)
		self:Fx(perfect and "PERFECT DOWNBLOCK" or "DOWNBLOCK", opp, "def")
		self:StartSeq("Stuffed_Block", w, opp)
	else
		if timing then
			self:Fx(timing, opp, "timing")
		end
		opp.shot = nil
		self:AddAdv(w, 25)
		self:Fx(m.label, w, "shot")
		self:StartSeq(m.finish, w, opp)
	end
end

------------------------------------------------------------------------------------------
-- Хендфайт
------------------------------------------------------------------------------------------
function Match:HandAction(w, opp, t)
	local H = Config.Hands
	local A = Moves.Actions

	-- 1) отбить чужой захват шеи (парирование)
	if opp.action == "Reach" and opp.reachPending then
		local rel = t - opp.actionT0
		if rel >= H.ParryFrom and rel <= H.ParryTo then
			opp.reachPending = false
			self:SetAction(w, "Parry", t, A.Parry.busy, 0)
			self:SetAction(opp, "Stunned", now(), A.Stunned.busy, A.Stunned.lockMove)
			self:AddAdv(w, H.AdvParry)
			self:Fx("PARRY", w, "hand")
			return
		end
	end

	-- 2) сорвать снэп, пока соперник его готовит
	if opp.action == "Snap" and opp.snapPending then
		local rel = t - opp.actionT0
		if rel <= H.SnapTime then
			opp.snapPending = false
			self:SetTie(opp, false)
			self:SetAction(w, "Clear", t, A.Clear.busy, 0)
			self:SetAction(opp, "Stunned", now(), A.Stunned.busy, A.Stunned.lockMove)
			self:AddAdv(w, H.AdvClear + 6)
			self:Fx("CLEARED", w, "hand")
			return
		end
	end

	-- 3) держу шею — снэп вниз
	if w.tie then
		local id = self:SetAction(w, "Snap", t, A.Snap.busy, A.Snap.lockMove)
		w.snapPending = true
		self:After(t + H.SnapTime, function()
			if w.actionId ~= id or not w.snapPending then
				return
			end
			w.snapPending = false
			if self.seq or self.resetting or not w.tie then
				return
			end
			local o = self:Other(w)
			if not o or o.shot then
				return
			end
			o.snappedUntil = now() + H.SnappedTime
			o.defense = nil
			self:SetTie(o, false)
			self:SetAction(o, "Snapped", now(), A.Snapped.busy, A.Snapped.lockMove)
			self:AddAdv(w, H.AdvSnap)
			self:Fx("SNAP DOWN", w, "hand")
		end)
		return
	end

	-- 4) меня держат за шею — снять захват
	if opp.tie then
		self:SetTie(opp, false)
		self:SetAction(w, "Clear", t, A.Clear.busy, 0)
		self:AddAdv(w, H.AdvClear)
		return
	end

	-- 5) захват шеи (collar tie)
	local id = self:SetAction(w, "Reach", t, A.Reach.busy, 0)
	w.reachPending = true
	self:After(t + H.ReachTime, function()
		if w.actionId ~= id or not w.reachPending then
			return
		end
		w.reachPending = false
		if self.seq or self.resetting then
			return
		end
		local o = self:Other(w)
		if not o or o.shot then
			return
		end
		if flatDist(w.root, o.root) <= H.TieRange + 0.4 then
			self:SetTie(w, true)
			self:AddAdv(w, H.AdvReach)
			self:Fx("COLLAR TIE", w, "hand")
		end
	end)
end

------------------------------------------------------------------------------------------
-- Парные связки
------------------------------------------------------------------------------------------
function Match:StartSeq(name, A, D)
	local s = Moves.Sequences[name]
	local t = now()
	local g = Config.Character.GroundOffset
	local aPos, dPos = A.root.Position, D.root.Position
	local ground = Vector3.new(aPos.X, aPos.Y - g, aPos.Z)
	local dir = Vector3.new(dPos.X - aPos.X, 0, dPos.Z - aPos.Z)
	if dir.Magnitude < 0.05 then
		local lv = A.root.CFrame.LookVector
		dir = Vector3.new(lv.X, 0, lv.Z)
	end
	dir = dir.Unit
	local anchor = CFrame.lookAt(ground, ground + dir)
	for _, w in ipairs({ A, D }) do
		w.shot = nil
		w.defense = nil
		w.reachPending = false
		w.snapPending = false
		self:SetTie(w, false)
		w.action = name
		w.actionId = w.actionId + 1
		w.busyUntil = t + s.dur + 30
		w.lockUntil = t + s.dur + 30
	end
	self:Freeze(A, anchor * CFrame.new(0, g, 0))
	self:Freeze(D, anchor * CFrame.new(0, g, -s.dDist) * CFrame.Angles(0, math.pi, 0))
	local seq = { name = name, A = A, D = D, t0 = t, anchor = anchor, def = s }
	self.seq = seq
	self:Broadcast({ type = "Seq", name = name, a = A.model, d = D.model, t0 = t, anchor = anchor })
	self:After(t + s.dur, function()
		self:EndSeq(seq)
	end)
	if A.bot then
		A.bot:OnSeq(seq, "A")
	end
	if D.bot then
		D.bot:OnSeq(seq, "D")
	end
end

function Match:TryGoBehind(w, t)
	local seq = self.seq
	if not seq or seq.goBehindUsed or w ~= seq.D then
		return
	end
	local gb = seq.def.goBehind
	if not gb then
		return
	end
	local rel = t - seq.t0
	if rel >= gb[1] and rel <= gb[2] then
		seq.goBehindUsed = true
		self:Fx("GO BEHIND", w, "shot")
		self:StartSeq("GoBehind", seq.A, seq.D)
	end
end

function Match:EndSeq(seq)
	if self.seq ~= seq then
		return
	end
	local s = seq.def
	local g = Config.Character.GroundOffset
	local function place(w, fo)
		local cf = seq.anchor * CFrame.new(fo[1], g, -fo[2]) * CFrame.Angles(0, math.rad(fo[3]), 0)
		w.root.CFrame = cf
	end
	place(seq.A, s.final.A)
	place(seq.D, s.final.D)
	if s.scorer then
		local scorer = (s.scorer == "A") and seq.A or seq.D
		self:AddScore(scorer, Config.Scoring.Takedown)
		self:Fx("TAKEDOWN +" .. Config.Scoring.Takedown, scorer, "score")
		self:After(now() + Config.Scoring.ResetDelay, function()
			if self.seq == seq then
				self:Reset()
			end
		end)
	else
		self.seq = nil
		local t = now()
		for _, w in ipairs({ seq.A, seq.D }) do
			w.action = nil
			w.busyUntil = t
			w.lockUntil = t
			self:Release(w)
		end
		self:Broadcast({ type = "Neutral", ws = { seq.A.model, seq.D.model } })
	end
end

------------------------------------------------------------------------------------------
-- Кадр сервера
------------------------------------------------------------------------------------------
function Match:Update(dt)
	local t = now()
	-- таймеры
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

	local A, B = self.slots.A, self.slots.B
	if A and B and not self.seq and not self.resetting then
		local dist = flatDist(A.root, B.root)
		for _, w in ipairs({ A, B }) do
			if w.tie then
				if dist > Config.Hands.TieBreakDistance then
					self:SetTie(w, false)
				else
					self:AddAdv(w, Config.Hands.AdvTieHoldPerSec * dt)
				end
			end
		end
		-- выход за круг -> развести в центр
		local limit = Config.Mat.CircleDiameter / 2 + Config.Mat.OutOfBoundsGrace
		for _, w in ipairs({ A, B }) do
			local p = w.root.Position - self.center.Position
			if Vector3.new(p.X, 0, p.Z).Magnitude > limit and not w.shot and not self:Other(w).shot then
				self:Fx("OUT OF BOUNDS", nil, "info")
				self:Reset("OUT OF BOUNDS")
				break
			end
		end
	end

	-- затухание преимущества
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

return Match
