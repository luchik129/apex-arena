--!nonstrict
-- Видимые борцы (только на клиенте).
-- Для каждого борца (тег "Wrestler") строим блочное тело и каждый кадр считаем позу:
--   процедурная стойка (дыхание, наклон по движению, «пальпация» руками, захват шеи)
-- + процедурная работа ног (ступни ставятся и переступают, не скользят)
-- + клипы приёмов/связок с плавными переходами.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Rig = require(Shared:WaitForChild("Rig"))
local Pose = require(Shared:WaitForChild("Pose"))
local Anims = require(Shared:WaitForChild("Anims"))
local Animator = require(Shared:WaitForChild("Animator"))
local Net = require(Shared:WaitForChild("Net"))

local V = Vector3.new
local STANCE = Pose.Stance()
local HEAD_PARTS = { "Head", "EarL", "EarR", "Strap", "ChinStrap", "EyeL", "EyeR", "Hair" }

local Visuals = {}
Visuals.__index = Visuals

local SOUNDS = {
	Swoosh = "rbxasset://sounds/swoosh.wav",
	Slam = "rbxasset://sounds/action_jump_land.mp3",
	Step = "rbxasset://sounds/action_footsteps_plastic.mp3",
	Score = "rbxasset://sounds/electronicpingshort.wav",
	Slap = "rbxasset://sounds/clickfast.wav",
}

function Visuals.new()
	local self = setmetatable({}, Visuals)
	self.ws = {}
	self.folder = Instance.new("Folder")
	self.folder.Name = "WrestleVisuals"
	self.folder.Parent = workspace
	self.player = Players.LocalPlayer
	self.sounds = {}
	for k, id in pairs(SOUNDS) do
		local s = Instance.new("Sound")
		s.SoundId = id
		s.Volume = (k == "Step") and 0.25 or 0.7
		s.Parent = SoundService
		self.sounds[k] = s
	end
	for _, m in ipairs(CollectionService:GetTagged("Wrestler")) do
		self:Add(m)
	end
	CollectionService:GetInstanceAddedSignal("Wrestler"):Connect(function(m)
		self:Add(m)
	end)
	CollectionService:GetInstanceRemovedSignal("Wrestler"):Connect(function(m)
		self:Remove(m)
	end)
	return self
end

function Visuals:Play(name, pitch)
	local s = self.sounds[name]
	if s then
		s.PlaybackSpeed = pitch or (0.95 + math.random() * 0.1)
		SoundService:PlayLocalSound(s)
	end
end

local function palette(model)
	local C = Config.Colors
	local corner = model:GetAttribute("Corner") or "A"
	local skin = C.Skin[model:GetAttribute("Skin") or 1] or C.Skin[1]
	return {
		Skin = skin,
		Singlet = corner == "A" and C.SingletA or C.SingletB,
		Trim = corner == "A" and C.TrimA or C.TrimB,
		Anklet = corner == "A" and C.AnkleA or C.AnkleB,
		Shoe = C.Shoe,
		Headgear = C.Headgear,
		Eye = Color3.fromRGB(20, 20, 20),
		Hair = Color3.fromRGB(45, 32, 22),
	}
end

function Visuals:Add(model)
	if self.ws[model] or not model:IsA("Model") then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5)
	if not root then
		return
	end
	local rig, parts, list = Rig.Build("Vis_" .. model.Name, palette(model))
	rig.Parent = self.folder
	local e = {
		model = model,
		root = root,
		rig = rig,
		parts = parts,
		list = list,
		anim = Animator.new(),
		feet = { L = {}, R = {} },
		vel = Vector3.zero,
		lastPos = root.Position,
		visPos = root.Position,
		phase = math.random() * 10,
		isLocal = (model == self.player.Character),
		controlled = false,
		cfs = {},
		stepSide = "L",
	}
	self.ws[model] = e
	local function recolor()
		local pal = palette(model)
		for _, p in ipairs(list) do
			local slot = nil
			for _, d in ipairs(Rig.Details) do
				if d[1] == p.Name then
					slot = d[5]
				end
			end
			if not slot then
				local n = p.Name
				if n == "Pelvis" or n == "Torso" then
					slot = "Singlet"
				elseif n == "FootL" or n == "FootR" then
					slot = "Shoe"
				else
					slot = "Skin"
				end
			end
			p.Color = pal[slot] or p.Color
		end
	end
	model:GetAttributeChangedSignal("Corner"):Connect(recolor)
	model:GetAttributeChangedSignal("Skin"):Connect(recolor)
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(workspace) then
			self:Remove(model)
		end
	end)
end

function Visuals:Remove(model)
	local e = self.ws[model]
	if e then
		e.rig:Destroy()
		if e.ring then
			e.ring:Destroy()
		end
		self.ws[model] = nil
	end
end

function Visuals:Get(model)
	return self.ws[model]
end

function Visuals:Opponent(model)
	local ov = model and model:FindFirstChild("Opponent")
	return ov and ov.Value or nil
end

function Visuals:SetFirstPerson(model, on)
	local e = self.ws[model]
	if not e then
		return
	end
	for _, n in ipairs(HEAD_PARTS) do
		local p = e.parts[n]
		if p then
			p.LocalTransparencyModifier = on and 1 or 0
		end
	end
end

------------------------------------------------------------------------------------------
-- События
------------------------------------------------------------------------------------------
function Visuals:PlayLocal(model, name, t0)
	local e = self.ws[model]
	local anim = Anims.Free[name]
	if not e or not anim then
		return
	end
	e.anim:Play(name, anim, t0, 1, nil, Net.Now())
	e.pred = { name = name, t = t0 }
	if Moves.Shots[name] then
		self:Play("Swoosh", 0.9)
	end
end

function Visuals:CancelLocal(model)
	local e = self.ws[model]
	if e and e.pred then
		e.pred = nil
		e.anim:Stop(Net.Now(), 0.15)
	end
end

function Visuals:Telegraph(e)
	if not Config.ShowTelegraph then
		return
	end
	if e.ring then
		e.ring:Destroy()
	end
	local ring = Instance.new("Part")
	ring.Name = "Telegraph"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 210, 60)
	ring.Transparency = 0.25
	ring.Size = V(0.05, 2.5, 2.5)
	local g = e.anim.rootCF or CFrame.new(e.root.Position - V(0, Config.Character.GroundOffset, 0))
	ring.CFrame = CFrame.new(g.Position + V(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = self.folder
	e.ring = ring
	TweenService:Create(ring, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = V(0.05, 6, 6),
		Transparency = 1,
	}):Play()
	task.delay(0.45, function()
		if ring.Parent then
			ring:Destroy()
		end
	end)
end

function Visuals:OnEvent(ev)
	local now = Net.Now()
	if ev.type == "Act" then
		local e = self.ws[ev.w]
		if not e then
			return
		end
		if e.pred and e.pred.name == ev.a and math.abs(e.pred.t - ev.t0) < 0.45 then
			e.pred = nil
			return
		end
		e.pred = nil
		local anim = Anims.Free[ev.a]
		if anim then
			e.anim:Play(ev.a, anim, ev.t0, ev.speed or 1, nil, now)
		end
		if Moves.Shots[ev.a] then
			self:Play("Swoosh", 0.9)
			if not e.isLocal then
				self:Telegraph(e)
			end
		elseif ev.a == "Sprawl" or ev.a == "Snap" then
			self:Play("Swoosh", 1.2)
		elseif ev.a == "Parry" or ev.a == "Clear" then
			self:Play("Slap")
		end
	elseif ev.type == "Seq" then
		local s = Anims.Seq[ev.name]
		local ea, ed = self.ws[ev.a], self.ws[ev.d]
		if s and ea then
			ea.pred = nil
			ea.anim:Play(ev.name, s.A, ev.t0, 1, ev.anchor, now, 0.1)
		end
		if s and ed then
			ed.pred = nil
			ed.anim:Play(ev.name, s.D, ev.t0, 1, ev.anchor, now, 0.1)
		end
		if string.sub(ev.name, 1, 3) == "TD_" or ev.name == "GoBehind" then
			local delay = (ev.name == "GoBehind") and 0.35 or 0.7
			task.delay(math.max(0, ev.t0 + delay - now), function()
				self:Play("Slam", 0.8)
				self.lastSlam = Net.Now()
			end)
		else
			self:Play("Slam", 1.3)
			self.lastSlam = now
		end
	elseif ev.type == "Neutral" then
		for _, m in ipairs(ev.ws or {}) do
			local e = self.ws[m]
			if e then
				e.pred = nil
				e.anim:Stop(now, 0.2)
			end
		end
	elseif ev.type == "Reject" then
		self:CancelLocal(self.player.Character)
	elseif ev.type == "Fx" and ev.kind == "score" then
		self:Play("Score", 1)
	end
end

------------------------------------------------------------------------------------------
-- Кадр
------------------------------------------------------------------------------------------
local function groundCF(pos, look)
	local f = V(look.X, 0, look.Z)
	if f.Magnitude < 1e-3 then
		f = V(0, 0, -1)
	end
	return CFrame.lookAt(pos, pos + f.Unit)
end

-- Процедурная базовая поза
function Visuals:BuildBase(e, rootCF, oppE, now)
	local b = Pose.Copy(STANCE)
	local lv = rootCF:VectorToObjectSpace(e.vel)
	local fwd, side = -lv.Z, lv.X
	local speed = e.vel.Magnitude
	b.hip = b.hip + V(0, -math.min(speed, 9) * 0.02, 0)
	b.hipRot = b.hipRot + V(math.clamp(fwd, -9, 9) * 0.9, 0, math.clamp(side, -9, 9) * 1.4)
	b.chest = b.chest + V(math.sin(now * 2.2 + e.phase) * 1.6, 0, 0)
	local model = e.model
	local myTie = model:GetAttribute("Tie") == true
	if oppE then
		local d = (oppE.visPos - e.visPos)
		local dist = V(d.X, 0, d.Z).Magnitude
		if dist < 7.5 then
			-- хендфайт: руки тянутся к середине, «пальпируют» руки соперника
			local p = now * 3 + e.phase
			local reachF = math.clamp(dist * 0.5 + 0.1, 1.35, 2.0)
			b.handR = V(0.3 + math.sin(p * 1.3) * 0.08, 2.6 + math.sin(p * 2.1) * 0.09, reachF + math.sin(p * 1.7) * 0.13)
			b.handL = V(-0.66 + math.sin(p * 1.1 + 1) * 0.08, 2.72 + math.sin(p * 1.9 + 2) * 0.09, reachF - 0.18 + math.sin(p * 1.5 + 3) * 0.13)
		end
		if myTie then
			b.handR = { part = "Head", o = V(0.05, -0.45, 0.45), fb = V(0.3, 3.3, 2.4) }
			b.elbowR = V(1, -0.3, -0.4)
			b.chest = b.chest + V(4, -14, 0)
			b.hip = b.hip + V(0, 0, 0.1)
		end
		if oppE.model:GetAttribute("Tie") == true then
			-- меня держат за шею: голова ниже, руки — на его предплечье
			b.head = b.head + V(12, 0, 6)
			b.chest = b.chest + V(6, 0, 0)
			b.handL = { part = "LowerArmR", o = V(0, 0.1, 0), fb = V(-0.3, 2.8, 1.6) }
		end
	end
	return b
end

-- Процедурная работа ног: ступня стоит, пока не «отстанет», потом делает шаг-дугу
function Visuals:StepFeet(e, rootCF, now, dt)
	local speed = e.vel.Magnitude
	local lead = e.vel * 0.12
	local ground = rootCF.Position.Y
	local out = {}
	local errs = {}
	for _, side in ipairs({ "L", "R" }) do
		local f = e.feet[side]
		local loc = side == "L" and STANCE.footL or STANCE.footR
		local desired = rootCF * V(loc.X, 0, -loc.Z) + lead
		desired = V(desired.X, ground + loc.Y, desired.Z)
		f.desired = desired
		if not f.pos then
			f.pos = desired
		end
		if f.stepping then
			local a = (now - f.t0) / f.dur
			if a >= 1 then
				f.stepping = false
				f.pos = f.to
				if speed > 3 and e.isLocal then
					self:Play("Step", 0.9 + math.random() * 0.3)
				end
			else
				f.to = V(desired.X, ground + loc.Y, desired.Z)
			end
		end
		errs[side] = (V(f.pos.X, 0, f.pos.Z) - V(desired.X, 0, desired.Z)).Magnitude
	end
	-- какую ступню переставить
	local L, R = e.feet.L, e.feet.R
	local thresh = 0.42
	if not L.stepping and not R.stepping then
		local side = (errs.L > errs.R) and "L" or "R"
		if errs[side] > thresh then
			local f = e.feet[side]
			f.stepping = true
			f.from = f.pos
			f.to = f.desired
			f.t0 = now
			f.dur = math.clamp(0.2 - speed * 0.009, 0.11, 0.2)
		end
	elseif (errs.L > 1.3 and not L.stepping) or (errs.R > 1.3 and not R.stepping) then
		-- сильно отстала — шагаем обеими
		for _, side in ipairs({ "L", "R" }) do
			local f = e.feet[side]
			if not f.stepping and errs[side] > 1.3 then
				f.stepping = true
				f.from = f.pos
				f.to = f.desired
				f.t0 = now
				f.dur = 0.12
			end
		end
	end
	for _, side in ipairs({ "L", "R" }) do
		local f = e.feet[side]
		if f.stepping then
			local a = math.clamp((now - f.t0) / f.dur, 0, 1)
			local s = a * a * (3 - 2 * a)
			local p = f.from:Lerp(f.to, s)
			out[side] = p + V(0, math.sin(a * math.pi) * 0.28, 0)
		else
			out[side] = V(f.pos.X, ground + (side == "L" and STANCE.footL.Y or STANCE.footR.Y), f.pos.Z)
		end
	end
	return out
end

function Visuals:Update(dt)
	local now = Net.Now()
	local G = Config.Character.GroundOffset
	local entries = {}
	for model, e in pairs(self.ws) do
		if not model.Parent or not e.root.Parent then
			self:Remove(model)
		else
			table.insert(entries, e)
		end
	end
	-- 1) корни, скорость, база
	local myChar = self.player.Character
	for _, e in ipairs(entries) do
		e.isLocal = (e.model == myChar)
		local rp = e.root.Position
		local inst = (rp - e.lastPos) / math.max(dt, 1 / 240)
		e.lastPos = rp
		inst = V(inst.X, 0, inst.Z)
		if inst.Magnitude > 40 then
			inst = Vector3.zero -- телепорт
			e.visPos = rp
		end
		e.vel = e.vel:Lerp(inst, 1 - math.exp(-14 * dt))
		if e.isLocal then
			e.visPos = rp
		else
			e.visPos = e.visPos:Lerp(rp, 1 - math.exp(-28 * dt))
			if (e.visPos - rp).Magnitude > 6 then
				e.visPos = rp
			end
		end
		e.physRoot = groundCF(e.visPos - V(0, G, 0), e.root.CFrame.LookVector)
		e.oppModel = self:Opponent(e.model)
		-- безопасность: «висящий» удерживаемый клип без ответа сервера
		local tr = e.anim.track
		if tr and not tr.anchor and tr.anim.hold and e.anim:TrackTime(now) > tr.anim.dur + 1.2 then
			e.anim:Stop(now, 0.2)
		end
	end
	for _, e in ipairs(entries) do
		local oppE = e.oppModel and self.ws[e.oppModel] or nil
		e.oppE = oppE
		e.base = self:BuildBase(e, e.physRoot, oppE, now)
		-- кто сейчас управляет ногами
		local tr = e.anim.track
		local controlled = tr ~= nil and (tr.anchor ~= nil or tr.anim.keys.footL ~= nil or tr.anim.keys.footR ~= nil)
		if e.controlled and not controlled then
			-- клип закончился: ставим ступни туда, где они реально стоят
			local cf = e.anim.parts
			for _, side in ipairs({ "L", "R" }) do
				local a = cf["Ankle" .. side]
				if a then
					e.feet[side].pos = a
					e.feet[side].stepping = false
				end
			end
		end
		e.controlled = controlled
		if controlled then
			local out = {}
			for _, side in ipairs({ "L", "R" }) do
				local f = e.feet[side]
				out[side] = f.pos or (e.physRoot * V(0, 0.3, 0))
			end
			e.feetWorld = out
		else
			e.feetWorld = self:StepFeet(e, e.physRoot, now, dt)
		end
	end
	-- 2) поза: два прохода, чтобы руки точно цеплялись за соперника в этом же кадре
	for pass = 1, 2 do
		for _, e in ipairs(entries) do
			local oppParts = e.oppE and e.oppE.anim.parts or nil
			local lookAt = oppParts and oppParts.Head and oppParts.Head.Position or nil
			e.anim:Evaluate(now, e.physRoot, e.base, e.feetWorld, oppParts, lookAt)
		end
	end
	-- 3) применяем
	local parts, cfs = {}, {}
	for _, e in ipairs(entries) do
		local solved = e.anim.parts
		for _, p in ipairs(e.list) do
			local cf = solved[p.Name]
			if cf then
				table.insert(parts, p)
				table.insert(cfs, cf)
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Для камеры
function Visuals:PartCF(model, name)
	local e = self.ws[model]
	return e and e.anim.parts[name] or nil
end

function Visuals:VisualRoot(model)
	local e = self.ws[model]
	return e and e.anim.rootCF or nil
end

function Visuals:TrackName(model)
	local e = self.ws[model]
	return e and e.anim.track and e.anim.track.name or nil, e and e.anim:TrackTime(Net.Now()) or 0
end

return Visuals
