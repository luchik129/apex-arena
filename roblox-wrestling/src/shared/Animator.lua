--!nonstrict
-- Чистая логика анимации одного борца (без Instance): база + клип + плавные переходы.
-- Используется клиентом (Visuals) и офлайн-стендом для проверки поз.

local Pose = require(script.Parent.Pose)
local Rig = require(script.Parent.Rig)

local Animator = {}
Animator.__index = Animator

local BLEND_IN = 0.12

function Animator.new()
	local self = setmetatable({}, Animator)
	self.track = nil -- { anim, t0, speed, anchor (CFrame|nil), name, blend }
	self.snapshot = nil -- поза в момент смены клипа (для плавного перехода)
	self.snapRoot = nil
	self.snapT = 0
	self.snapBlend = BLEND_IN
	self.pose = nil -- последняя итоговая поза (мировые pos)
	self.rootCF = nil -- последний визуальный корень
	self.parts = {} -- последние CFrame частей
	return self
end

-- Запустить клип. anchor — CFrame якоря для парной связки (или nil).
function Animator:Play(name, anim, t0, speed, anchor, now, blend)
	self:_snap(now, blend)
	self.track = { name = name, anim = anim, t0 = t0, speed = speed or 1, anchor = anchor }
end

-- Плавно перейти от текущей позы к тому, что будет дальше (смена позиции без клипа)
function Animator:Blend(now, blend)
	self:_snap(now, blend or 0.25)
end

function Animator:Stop(now, blend)
	if self.track then
		self:_snap(now, blend or 0.16)
		self.track = nil
	end
end

function Animator:_snap(now, blend)
	if self.pose then
		self.snapshot = Pose.Copy(self.pose)
		self.snapRoot = self.rootCF
		self.snapT = now
		self.snapBlend = blend or BLEND_IN
	end
end

function Animator:TrackTime(now)
	local tr = self.track
	if not tr then
		return 0
	end
	return (now - tr.t0) * tr.speed
end

-- Посчитать кадр.
-- physRootCF — корень из физики (точка на полу), baseLocal — базовая поза (локальная),
-- feetWorld — {L=, R=} мировые точки ступней от процедурной походки (или nil),
-- opp — CFrame частей соперника, lookAt — куда смотреть.
function Animator:Evaluate(now, physRootCF, baseLocal, feetWorld, opp, lookAt)
	local tr = self.track
	local rootCF = physRootCF
	local t = 0
	if tr then
		t = (now - tr.t0) * tr.speed
		local anim = tr.anim
		if t >= anim.dur and not anim.hold and not tr.anchor then
			self:Stop(now, 0.16)
			tr = nil
		end
	end

	if tr and tr.anchor then
		local rs = Pose.Sample(tr.anim, math.min(t, tr.anim.dur), {}, tr.anchor, opp, {})
		local r = rs.root or Vector3.zero
		local yaw = rs.yaw or 0
		rootCF = tr.anchor * CFrame.new(r.X, 0, -r.Z) * CFrame.Angles(0, math.rad(yaw), 0)
	end

	-- базовая поза в мире
	local base
	if baseLocal.__world then
		base = Pose.Copy(baseLocal) -- уже в мире (позиционные позы из Stances)
		base.__world = nil
	else
		base = Pose.Worldify(Pose.Copy(baseLocal), rootCF, opp)
	end
	if feetWorld and not (tr and tr.anchor) then
		base.footL = feetWorld.L
		base.footR = feetWorld.R
	end

	local pose = base
	if tr then
		local s = Pose.Sample(tr.anim, math.min(t, tr.anim.dur), base, rootCF, opp, {})
		s.root = nil
		s.yaw = nil
		pose = Pose.Blend(base, s, 1)
	end

	-- плавный переход от снимка
	if self.snapshot then
		local a = (now - self.snapT) / self.snapBlend
		if a >= 1 then
			self.snapshot = nil
		else
			a = Pose.Ease("inout", math.clamp(a, 0, 1))
			pose = Pose.Blend(self.snapshot, pose, a)
			if self.snapRoot then
				rootCF = self.snapRoot:Lerp(rootCF, a)
			end
		end
	end

	self.pose = pose
	self.rootCF = rootCF
	Rig.Solve(rootCF, pose, self.parts, lookAt)
	return self.parts, rootCF, t
end

return Animator
