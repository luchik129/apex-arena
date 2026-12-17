--!nonstrict
-- Спарринг-бот. Жмёт те же «кнопки», что и игрок (через Match:HandleInput),
-- поэтому подчиняется тем же таймингам. Уровень 1-3 меняет реакцию и точность.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))

local BotAI = {}
BotAI.__index = BotAI

local LEVELS = {
	[1] = { react = { 0.3, 0.5 }, correct = 0.5, defendChance = 0.6, parry = 0.12, clear = 0.3,
		shotEvery = { 3.5, 6.5 }, goBehind = 0.3, punish = 0.3, speed = 0.75 },
	[2] = { react = { 0.2, 0.36 }, correct = 0.75, defendChance = 0.85, parry = 0.3, clear = 0.55,
		shotEvery = { 2.2, 4.5 }, goBehind = 0.6, punish = 0.6, speed = 0.9 },
	[3] = { react = { 0.13, 0.26 }, correct = 0.92, defendChance = 0.97, parry = 0.5, clear = 0.8,
		shotEvery = { 1.4, 3.2 }, goBehind = 0.9, punish = 0.9, speed = 1 },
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
	self.circle = 1
	self.wantDist = 4.8
	self.nextThink = 0
	local t = workspace:GetServerTimeNow()
	self.nextShot = t + 2.5
	self.nextHand = t + 1.2
	return self
end

function BotAI:Level()
	return LEVELS[self.match.botLevel] or LEVELS[2]
end

function BotAI:Press(action, at)
	local match, w = self.match, self.w
	match:After(at, function()
		if match.slots[w.corner] == w then
			match:HandleInput(w, action, workspace:GetServerTimeNow())
		end
	end)
end

-- Соперник начал проход: решаем, успеем ли и чем защищаться
function BotAI:OnOpponentShot(shot)
	local L = self:Level()
	if math.random() > L.defendChance then
		return
	end
	local best
	if shot.name == "SingleLeg" then
		best = "Downblock"
	elseif shot.name == "DoubleLeg" then
		best = "Sprawl"
	else
		best = math.random() < 0.6 and "Sprawl" or "Downblock"
	end
	local pick = best
	if math.random() > L.correct then
		pick = (best == "Sprawl") and "Downblock" or "Sprawl"
	end
	local react = rnd(L.react[1], L.react[2])
	self:Press(pick, shot.t0 + react)
end

function BotAI:OnOpponentAction(name, t0)
	local L = self:Level()
	if name == "Reach" and math.random() < L.parry then
		self:Press("Hand", t0 + rnd(0.07, 0.2))
	elseif name == "Snap" and math.random() < L.parry * 0.8 then
		self:Press("Hand", t0 + rnd(0.06, 0.2))
	end
end

function BotAI:OnSeq(seq, role)
	local L = self:Level()
	if role == "D" and seq.def.goBehind and math.random() < L.goBehind then
		local gb = seq.def.goBehind
		self:Press("Hand", seq.t0 + rnd(gb[1] + 0.05, math.min(gb[2] - 0.05, gb[1] + 0.45)))
	end
end

function BotAI:PickShot(dist)
	local w = self.w
	local options = {}
	for name, m in pairs(Moves.Shots) do
		if dist >= m.range[1] and dist <= m.range[2] - 0.4 then
			local weight = 1
			if name == "HighCrotch" and w.tie then
				weight = 3
			end
			if name == "DoubleLeg" and dist > 5.5 then
				weight = 2
			end
			table.insert(options, { name, weight })
		end
	end
	if #options == 0 then
		return nil
	end
	local total = 0
	for _, o in ipairs(options) do
		total = total + o[2]
	end
	local r = math.random() * total
	for _, o in ipairs(options) do
		r = r - o[2]
		if r <= 0 then
			return o[1]
		end
	end
	return options[1][1]
end

function BotAI:Update(dt, t)
	local w, match = self.w, self.match
	local root, hum = w.root, w.hum
	if not root or not root.Parent then
		return
	end
	if match.seq or match.resetting or root.Anchored then
		local lv = root.CFrame.LookVector
		self.yaw = math.atan2(-lv.X, -lv.Z)
		self.vel = Vector3.zero
		-- после свистка не стреляем мгновенно
		local L0 = self:Level()
		self.nextShot = math.max(self.nextShot, t + rnd(0.9, 1.6) + L0.shotEvery[1] * 0.3)
		self.nextHand = math.max(self.nextHand, t + rnd(0.4, 1.0))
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

	-- разворот к сопернику (во время прохода направление зафиксировано)
	if not w.shot or (t - w.shot.t0) < w.shot.windup then
		local targetYaw = math.atan2(-dir.X, -dir.Z)
		local d = (targetYaw - self.yaw + math.pi) % (2 * math.pi) - math.pi
		self.yaw = self.yaw + d * math.min(1, dt * Config.Move.TurnRate)
	end
	root.CFrame = CFrame.new(pos) * CFrame.Angles(0, self.yaw, 0)
	local fwd = root.CFrame.LookVector

	local desired = Vector3.zero
	if w.shot then
		-- проход: подшаг на смене уровня, потом рывок до контакта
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
		-- «танец» в стойке: держим дистанцию и кружим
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
		-- не выходить за круг
		local fromCenter = flat(pos - match.center.Position)
		if fromCenter.Magnitude > Config.Mat.CircleDiameter / 2 - 3 then
			desired = desired - fromCenter.Unit * 6
		end
		desired = desired * L.speed
		local a = (desired.Magnitude > self.vel.Magnitude) and Config.Move.Accel or Config.Move.Decel
		local diff = desired - self.vel
		local step = a * dt
		if diff.Magnitude <= step then
			self.vel = desired
		else
			self.vel = self.vel + diff.Unit * step
		end
		-- не залезать в соперника
		local minSep = (w.tie or opp.tie) and Config.Move.TieSeparation or Config.Move.MinSeparation
		if dist < minSep and not opp.shot then
			self.vel = self.vel - dir * (minSep - dist) * 10
		end

		-- решения
		if t >= w.busyUntil and not opp.shot then
			local oppVulnerable = (opp.action == "Whiff" or opp.action == "Stunned" or opp.action == "Snapped"
				or opp.action == "Sprawl" or opp.action == "Downblock") and t < opp.busyUntil - 0.15
			if oppVulnerable and math.random() < L.punish * dt * 6 then
				local s = self:PickShot(dist)
				if s then
					match:HandleInput(w, s, t)
					self.nextShot = t + rnd(L.shotEvery[1], L.shotEvery[2])
				end
			elseif t >= self.nextShot then
				local s = self:PickShot(dist)
				if s then
					match:HandleInput(w, s, t)
				end
				self.nextShot = t + rnd(L.shotEvery[1], L.shotEvery[2]) * (s and 1 or 0.3)
			elseif dist < Config.Hands.TieRange and t >= self.nextHand then
				self.nextHand = t + rnd(0.7, 2.0)
				if opp.tie and math.random() < L.clear then
					match:HandleInput(w, "Hand", t)
				elseif w.tie and math.random() < 0.55 then
					match:HandleInput(w, "Hand", t)
				elseif not w.tie and not opp.tie and math.random() < 0.6 then
					match:HandleInput(w, "Hand", t)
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
