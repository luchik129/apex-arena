--!nonstrict
-- Управление своим борцом: плавный разгон/торможение, автодоворот к сопернику,
-- рывок на проходе, дистанция без «проникания», предсказание действий (мгновенный отклик).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Net = require(Shared:WaitForChild("Net"))
local Context = require(Shared:WaitForChild("Context"))

local InputRemote = Net.Get("Input")

local Controller = {}
Controller.__index = Controller

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

function Controller.new(visuals, input)
	local self = setmetatable({}, Controller)
	self.visuals = visuals
	self.input = input
	self.player = Players.LocalPlayer
	self.vel = Vector3.zero
	self.yaw = 0
	self.busyUntil = 0
	self.lockUntil = 0
	self.shot = nil
	self.oppShotUntil = 0
	self.inSeq = false
	self.frozen = false
	self.buffer = nil
	self.pushBack = 0
	self.held = {}
	return self
end

function Controller:SetCharacter(char)
	self.char = char
	self.root = char and char:WaitForChild("HumanoidRootPart", 10)
	self.hum = char and char:WaitForChild("Humanoid", 10)
	self.inSeq, self.frozen, self.shot = false, false, nil
	if self.hum then
		local S = Enum.HumanoidStateType
		for _, st in ipairs({ S.FallingDown, S.Ragdoll, S.Climbing, S.Swimming, S.Seated, S.Flying, S.PlatformStanding }) do
			pcall(function()
				self.hum:SetStateEnabled(st, false)
			end)
		end
		self.lobbyMode = nil
		self:SetLobbyMode(not self:Active())
	end
	if self.root then
		local lv = self.root.CFrame.LookVector
		self.yaw = math.atan2(-lv.X, -lv.Z)
	end
end

-- Лобби: обычная ходьба (стандартное управление Roblox), прыжок, корпус сам разворачивается по ходу.
-- На ковре: скорость и разворот ведёт Controller, прыжка нет.
function Controller:SetLobbyMode(on)
	local hum = self.hum
	if not hum or self.lobbyMode == on then
		return
	end
	self.lobbyMode = on
	local L = Config.Lobby
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, on)
	end)
	hum.UseJumpPower = true
	if on then
		hum.WalkSpeed = L.WalkSpeed
		hum.JumpPower = L.JumpPower
		hum.AutoRotate = true
	else
		hum.JumpPower = 0
		hum.AutoRotate = false
		hum:Move(Vector3.zero)
	end
	self.vel = Vector3.zero
end

function Controller:Active()
	return self.char and self.char:GetAttribute("Wrestler") == true and self.root and self.root.Parent ~= nil
end

function Controller:Opponent()
	local ov = self.char and self.char:FindFirstChild("Opponent")
	local m = ov and ov.Value
	if m and m.Parent then
		return m, m:FindFirstChild("HumanoidRootPart")
	end
	return nil, nil
end

------------------------------------------------------------------------------------------
-- Действия
------------------------------------------------------------------------------------------
-- Какое действие руками получится (то же правило, что на сервере) — для мгновенной анимации
function Controller:PredictHand(oppModel)
	local myGrip = self.char:GetAttribute("Grip") or ""
	if oppModel then
		local name, t = self.visuals:TrackName(oppModel)
		if name == "Reach" and t >= Config.Hands.ParryFrom and t <= Config.Hands.ParryTo then
			return "Parry"
		end
		if name == "Snap" and t <= Config.Hands.SnapTime then
			return "Clear"
		end
	end
	if myGrip == "Collar" then
		return "Snap"
	end
	if oppModel then
		local og = oppModel:GetAttribute("Grip") or ""
		if og == "Collar" then
			return "Clear"
		elseif og == "Wrist" then
			return nil -- вырываем руку удержанием
		end
	end
	return "Reach"
end

-- Какой проход выйдет (то же правило, что на сервере: хват + движение вбок)
function Controller:PredictShot()
	local lateral = 0
	local _, oppRoot = self:Opponent()
	if oppRoot and self.root then
		local to = flat(oppRoot.Position - self.root.Position)
		if to.Magnitude > 0.01 then
			lateral = self.vel:Dot(to.Unit:Cross(Vector3.yAxis))
		end
	end
	return Context.PickShot(self.char and self.char:GetAttribute("Grip") or "", lateral)
end

-- Какой проход сейчас идёт на меня (по анимации соперника)
function Controller:OppShot()
	local oppModel = self:Opponent()
	if not oppModel then
		return nil
	end
	local name = self.visuals:TrackName(oppModel)
	if name and Moves.Shots[name] then
		return name
	end
	return nil
end

-- Нажатие/отпускание кнопки-слота
function Controller:Slot(slot, down)
	if not self:Active() then
		return
	end
	local now = Net.Now()
	if not down then
		self.held[slot] = nil
		InputRemote:FireServer("R", slot, now)
		return
	end
	self.held[slot] = now
	local state = self.visuals:StateOf(self.char)
	if state ~= "Neutral" or self.frozen or self.root.Anchored then
		-- позиционная борьба: всё решает сервер, тут просто отправляем
		InputRemote:FireServer("P", slot, now)
		return
	end
	-- финт во время смены уровня: любая кнопка ещё раз
	if self.shot and now <= self.shot.t0 + self.shot.windup + Moves.FakeGrace then
		if slot == "S" or slot == "A" or slot == "H" then
			self.shot = nil
			local d = Moves.Actions.Fake
			self.busyUntil = now + d.busy
			self.lockUntil = now + d.lockMove
			self.visuals:PlayLocal(self.char, "Fake", now)
			InputRemote:FireServer("P", slot, now)
			return
		end
	end
	if now < self.busyUntil then
		-- буфер ввода: нажал чуть раньше — сработает, как только освободишься
		self.buffer = { slot = slot, untilT = now + 0.18 }
		return
	end
	self:DoPress(slot, now)
end

function Controller:DoPress(slot, now)
	self.buffer = nil
	local oppModel = self:Opponent()
	-- S: если соперник уже проходит — защита (спроул/блок), иначе — свой проход
	local incoming = (slot == "S" or slot == "D") and self:OppShot() or nil
	local shotName = (slot == "S" and not incoming) and self:PredictShot() or nil
	local animName = nil
	if shotName then
		local m = Moves.Shots[shotName]
		self.shot = { name = shotName, t0 = now, windup = m.windup, contact = now + m.windup + m.shoot, def = m }
		self.busyUntil = self.shot.contact + 2
		self.lockUntil = self.busyUntil
		animName = shotName
	elseif slot == "S" or slot == "D" then
		local name = Context.PickDefense(incoming and Moves.Shots[incoming] or nil)
		local d = Moves.Actions[name]
		self.busyUntil = now + d.busy
		self.lockUntil = now + d.lockMove
		if name == "Sprawl" then
			self.pushBack = now + 0.14
		end
		animName = name
	elseif slot == "A" then
		-- финт: дёрнулся в проход и остался на месте
		local d = Moves.Actions.Fake
		self.busyUntil = now + d.busy
		self.lockUntil = now + (d.lockMove or 0)
		animName = "Fake"
	elseif slot == "H" then
		animName = self:PredictHand(oppModel)
		local d = animName and Moves.Actions[animName]
		if d then
			self.busyUntil = now + d.busy
			self.lockUntil = now + (d.lockMove or 0)
		end
	end
	if animName then
		self.visuals:PlayLocal(self.char, animName, now)
	end
	InputRemote:FireServer("P", slot, now)
	-- если кнопку уже отпустили (сработал буфер) — сразу и отпускание
	if not self.held[slot] then
		InputRemote:FireServer("R", slot, now)
	end
end

function Controller:OnEvent(ev)
	if not self.char then
		return
	end
	local now = Net.Now()
	local me = self.char
	if ev.type == "Act" then
		if ev.w == me then
			local d = Moves.Actions[ev.a]
			if d then
				self.busyUntil = math.max(self.busyUntil, ev.t0 + d.busy)
				if ev.a == "Whiff" or ev.a == "Stunned" or ev.a == "Snapped" then
					self.shot = nil
					self.busyUntil = ev.t0 + d.busy
					self.lockUntil = ev.t0 + d.lockMove
				end
			end
		else
			local oppModel = self:Opponent()
			if ev.w == oppModel and Moves.Shots[ev.a] then
				local m = Moves.Shots[ev.a]
				self.oppShotUntil = ev.t0 + m.windup + m.shoot + 0.6
			end
		end
	elseif ev.type == "Pos" then
		if (ev.o == me or ev.d == me) and ev.state ~= "Neutral" then
			self.inSeq = true
			self.shot = nil
			self.vel = Vector3.zero
		end
	elseif ev.type == "Neutral" then
		for _, m in ipairs(ev.ws or {}) do
			if m == me then
				self.inSeq = false
				self.frozen = false
				self.shot = nil
				self.busyUntil = now
				self.lockUntil = now
				self.oppShotUntil = 0
				self.vel = Vector3.zero
				if self.root then
					local lv = self.root.CFrame.LookVector
					self.yaw = math.atan2(-lv.X, -lv.Z)
				end
			end
		end
	elseif ev.type == "Reset" then
		if me:GetAttribute("MatchId") == ev.m then
			self.frozen = true
			self.shot = nil
		end
	elseif ev.type == "Reject" then
		if self.shot or now < self.busyUntil then
			self.shot = nil
			self.busyUntil = now
			self.lockUntil = now
		end
	end
end

------------------------------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------------------------------
-- Направление WASD/стика для сервера (Config.Push): f — «в него»(+)/«от него»(−), s — вбок.
-- Шлём только при изменении (шаг 0.5) и раз в 0.6 с, пока держишь, — сервер считает старое устаревшим.
function Controller:SendPush(f, s)
	f = math.floor(math.clamp(f, -1, 1) * 2 + 0.5) / 2
	s = math.floor(math.clamp(s, 0, 1) * 2 + 0.5) / 2
	local t = os.clock()
	local changed = f ~= self.pushF or s ~= self.pushS
	local refresh = (f ~= 0 or s ~= 0) and t - (self.pushSent or 0) > 0.6
	if changed or refresh then
		self.pushF, self.pushS, self.pushSent = f, s, t
		InputRemote:FireServer("Push", f, s)
	end
end

function Controller:Update(dt)
	if not self:Active() then
		if self.hum and self.root and self.root.Parent then
			self:SetLobbyMode(true)
			-- бег: Shift на клавиатуре, сильный наклон стика (геймпад и тач отдают модуль хода сами)
			local L = Config.Lobby
			self.hum.WalkSpeed = self.input:Sprinting() and L.RunSpeed or L.WalkSpeed
		end
		return
	end
	self:SetLobbyMode(false)
	local root, hum = self.root, self.hum
	if root.Anchored or self.inSeq then
		self.vel = Vector3.zero
		hum:Move(Vector3.zero)
		local lv = root.CFrame.LookVector
		self.yaw = math.atan2(-lv.X, -lv.Z)
		-- в позициях: W — давить в него, S — назад, A/D — вбок (по клавишам/стику напрямую)
		local mv = self.input:GetMove()
		self:SendPush(mv.Y, math.abs(mv.X))
		return
	end
	local now = Net.Now()
	if self.buffer then
		if now > self.buffer.untilT then
			self.buffer = nil
		elseif now >= self.busyUntil then
			local b = self.buffer
			self.buffer = nil
			self:DoPress(b.slot, now)
		end
	end
	local M = Config.Move
	local oppModel, oppRoot = self:Opponent()
	local pos = root.Position
	local toOpp, dist = nil, math.huge
	if oppRoot then
		toOpp = flat(oppRoot.Position - pos)
		dist = toOpp.Magnitude
	end
	local dirOpp = (toOpp and dist > 0.01) and toOpp.Unit or nil

	-- ввод относительно камеры
	local mv = self.input:GetMove()
	local cam = workspace.CurrentCamera
	local cf = flat(cam.CFrame.LookVector)
	if cf.Magnitude < 1e-3 then
		cf = Vector3.new(0, 0, -1)
	end
	cf = cf.Unit
	local cr = cf:Cross(Vector3.yAxis)
	local wish = cr * mv.X + cf * mv.Y
	if wish.Magnitude > 1 then
		wish = wish.Unit
	end
	-- в стойке направление считаем относительно соперника: к нему / от него / кружение
	if dirOpp and dist < M.LockOnRange then
		local side = dirOpp:Cross(Vector3.yAxis)
		self:SendPush(wish:Dot(dirOpp), math.abs(wish:Dot(side)))
	else
		self:SendPush(0, 0)
	end

	-- разворот: к сопернику (lock-on), иначе — по движению
	local lockTurn = self.shot and (now - self.shot.t0) >= self.shot.windup
	if not lockTurn then
		local targetYaw = nil
		if dirOpp and dist < M.LockOnRange then
			targetYaw = math.atan2(-dirOpp.X, -dirOpp.Z)
		elseif wish.Magnitude > 0.1 then
			targetYaw = math.atan2(-wish.X, -wish.Z)
		end
		if targetYaw then
			local d = (targetYaw - self.yaw + math.pi) % (2 * math.pi) - math.pi
			self.yaw = self.yaw + d * math.min(1, dt * M.TurnRate)
		end
	end
	root.CFrame = CFrame.new(pos) * CFrame.Angles(0, self.yaw, 0)
	local fwd = root.CFrame.LookVector

	if self.shot then
		local m = self.shot.def
		local rel = now - self.shot.t0
		if rel < self.shot.windup then
			self.vel = fwd * m.windupStep
		elseif now < self.shot.contact then
			local remain = math.max(0, dist - m.contactDist)
			self.vel = fwd * math.clamp(remain / math.max(0.03, self.shot.contact - now), 0, 26)
		else
			self.vel = Vector3.zero
			if now > self.shot.contact + 1.2 then
				self.shot = nil -- сервер так и не ответил
				self.busyUntil = now
				self.lockUntil = now
			end
		end
	elseif now < self.lockUntil or self.frozen then
		self.vel = Vector3.zero
		if now < self.pushBack then
			self.vel = -fwd * 7
		end
	else
		local stam = (self.char:GetAttribute("Stamina") or 100) / 100
		local maxSpeed = M.StanceSpeed * (0.8 + 0.2 * stam)
		if wish.Magnitude > 0.05 and wish.Unit:Dot(fwd) < -0.3 then
			maxSpeed = M.BackSpeed
		end
		local desired = wish * maxSpeed
		local a = (desired.Magnitude >= self.vel.Magnitude) and M.Accel or M.Decel
		local diff = desired - self.vel
		local step = a * dt
		if diff.Magnitude <= step then
			self.vel = desired
		else
			self.vel = self.vel + diff.Unit * step
		end
	end

	-- корпус к корпусу без «проникания»; в захвате шеи — держимся рядом
	if dirOpp and not self.shot and now > self.oppShotUntil then
		local tied = ((self.char:GetAttribute("Grip") or "") ~= "") or (oppModel and (oppModel:GetAttribute("Grip") or "") ~= "")
		local minSep = tied and M.TieSeparation or M.MinSeparation
		if dist < minSep then
			self.vel = self.vel - dirOpp * (minSep - dist) * 10
		elseif tied and dist > M.TieSeparation + 0.5 then
			self.vel = self.vel + dirOpp * math.min(dist - M.TieSeparation - 0.5, 1.5) * 2.5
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

return Controller
