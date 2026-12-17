--!nonstrict
-- Управление своим борцом: плавный разгон/торможение, автодоворот к сопернику,
-- рывок на проходе, дистанция без «проникания», предсказание действий (мгновенный отклик).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Net = require(Shared:WaitForChild("Net"))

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
	return self
end

function Controller:SetCharacter(char)
	self.char = char
	self.root = char and char:WaitForChild("HumanoidRootPart", 10)
	self.hum = char and char:WaitForChild("Humanoid", 10)
	self.inSeq, self.frozen, self.shot = false, false, nil
	if self.hum then
		local S = Enum.HumanoidStateType
		for _, st in ipairs({ S.Jumping, S.FallingDown, S.Ragdoll, S.Climbing, S.Swimming, S.Seated, S.Flying, S.PlatformStanding }) do
			pcall(function()
				self.hum:SetStateEnabled(st, false)
			end)
		end
		self.hum.AutoRotate = false
	end
	if self.root then
		local lv = self.root.CFrame.LookVector
		self.yaw = math.atan2(-lv.X, -lv.Z)
	end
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
-- Какое действие руками получится (то же правило, что на сервере)
function Controller:PredictHand(oppModel)
	if self.char:GetAttribute("Tie") == true then
		return "Snap"
	end
	if oppModel then
		local name, t = self.visuals:TrackName(oppModel)
		if name == "Reach" and t >= Config.Hands.ParryFrom and t <= Config.Hands.ParryTo then
			return "Parry"
		end
		if name == "Snap" and t <= Config.Hands.SnapTime then
			return "Clear"
		end
		if oppModel:GetAttribute("Tie") == true then
			return "Clear"
		end
	end
	return "Reach"
end

function Controller:TryAction(name)
	if not self:Active() then
		return
	end
	local now = Net.Now()
	if self.inSeq then
		if name == "Hand" then
			InputRemote:FireServer(name, now) -- заход за спину после спроула
		end
		return
	end
	if self.frozen then
		return
	end
	if now < self.busyUntil then
		-- буфер ввода: нажал чуть раньше — сработает, как только освободишься
		self.buffer = { name = name, untilT = now + 0.18 }
		return
	end
	self.buffer = nil
	local oppModel = self:Opponent()
	local animName = name
	if Moves.Shots[name] then
		local m = Moves.Shots[name]
		self.shot = { name = name, t0 = now, windup = m.windup, contact = now + m.windup + m.shoot, def = m }
		self.busyUntil = self.shot.contact + 2
		self.lockUntil = self.busyUntil
	elseif name == "Sprawl" or name == "Downblock" then
		local d = Moves.Actions[name]
		self.busyUntil = now + d.busy
		self.lockUntil = now + d.lockMove
		if name == "Sprawl" then
			self.pushBack = now + 0.14
		end
	elseif name == "Hand" then
		animName = self:PredictHand(oppModel)
		local d = Moves.Actions[animName]
		self.busyUntil = now + d.busy
		self.lockUntil = now + (d.lockMove or 0)
	else
		return
	end
	self.visuals:PlayLocal(self.char, animName, now)
	InputRemote:FireServer(name, now)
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
	elseif ev.type == "Seq" then
		if ev.a == me or ev.d == me then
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
		self.shot = nil
		self.busyUntil = now
		self.lockUntil = now
	end
end

------------------------------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------------------------------
function Controller:Update(dt)
	if not self:Active() then
		return
	end
	local root, hum = self.root, self.hum
	if root.Anchored or self.inSeq then
		self.vel = Vector3.zero
		hum:Move(Vector3.zero)
		local lv = root.CFrame.LookVector
		self.yaw = math.atan2(-lv.X, -lv.Z)
		return
	end
	local now = Net.Now()
	if self.buffer then
		if now > self.buffer.untilT then
			self.buffer = nil
		elseif now >= self.busyUntil then
			local b = self.buffer
			self.buffer = nil
			self:TryAction(b.name)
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
		local maxSpeed = M.StanceSpeed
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
		local tied = (self.char:GetAttribute("Tie") == true) or (oppModel and oppModel:GetAttribute("Tie") == true)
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
