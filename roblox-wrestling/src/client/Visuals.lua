--!nonstrict
-- Позы борцов и судьи (только на клиенте).
-- Тело — это сам персонаж: R15-риг из шаблона (Humanoid + Animator + Motor6D), ничего не строим.
-- Каждый кадр для каждого борца (теги "Wrestler" / "Body") считаем позу и ставим её через
-- Motor6D.Transform (Shared/Body). Если в ReplicatedStorage/Animations для текущей ситуации
-- задана своя анимация (Shared/AnimSlots), телом управляет Animator, а мы не вмешиваемся:
--   * в стойке — процедурная стойка (дыхание, наклон по движению, руки в хендфайте,
--     захваты) + процедурная работа ног + клипы приёмов;
--   * в позициях (клинч, захват головы, партер, на спине) — позы из Stances,
--     смешанные по тому, кто побеждает в позиции (m), качанию корпуса и удержаниям;
--   * переходы — связки (тейкдауны) или «полёт» (бросок/возврат на ковёр) с ударом о ковёр.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Body = require(Shared:WaitForChild("Body"))
local AnimSlots = require(Shared:WaitForChild("AnimSlots"))
local Pose = require(Shared:WaitForChild("Pose"))
local Anims = require(Shared:WaitForChild("Anims"))
local Animator = require(Shared:WaitForChild("Animator"))
local Stances = require(Shared:WaitForChild("Stances"))
local Context = require(Shared:WaitForChild("Context"))
local Slider = require(Shared:WaitForChild("Slider"))
local Net = require(Shared:WaitForChild("Net"))

local Referee = require(script.Parent:WaitForChild("Referee"))

local V = Vector3.new
local STANCE = Pose.Stance()
local HEAD_PARTS = { "Head", "EarL", "EarR", "Strap", "ChinStrap", "EyeL", "EyeR", "Hair" }
local POSITIONAL = { Leg = true, Front = true, Mat = true, Exposure = true, Over = true }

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
	self.vs = {} -- визуальное состояние ковра: matchId -> { state, o, d, sub, kind, anchor }
	self.folders = {}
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
	self.referee = Referee.new(self)
	-- тела: борцы на коврах (тег Wrestler) и игроки в лобби/на трибунах (тег Body)
	for _, tag in ipairs({ "Wrestler", "Body" }) do
		for _, m in ipairs(CollectionService:GetTagged(tag)) do
			self:Add(m)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(m)
			self:Add(m)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(m)
			if not CollectionService:HasTag(m, "Wrestler") and not CollectionService:HasTag(m, "Body") then
				self:Remove(m)
			end
		end)
	end
	return self
end

function Visuals:Play(name, pitch)
	local s = self.sounds[name]
	if s then
		s.PlaybackSpeed = pitch or (0.95 + math.random() * 0.1)
		SoundService:PlayLocalSound(s)
	end
end

function Visuals:Folder(id)
	if not id then
		return nil
	end
	local f = self.folders[id]
	if f and f.Parent then
		return f
	end
	local matches = ReplicatedStorage:FindFirstChild("Matches")
	f = matches and matches:FindFirstChild("Mat" .. id)
	self.folders[id] = f
	return f
end

function Visuals:VS(id)
	local v = self.vs[id]
	if not v then
		v = { state = "Neutral" }
		self.vs[id] = v
	end
	return v
end

local function palette(model)
	local C = Config.Colors
	local corner = model:GetAttribute("Corner") or "A"
	local skin = C.Skin[model:GetAttribute("Skin") or 1] or C.Skin[1]
	local onMat = model:GetAttribute("Wrestler") == true
	return {
		Skin = skin,
		-- вне ковра — в тёмной разминочной форме, на ковре — синглет своего угла
		Singlet = (not onMat) and C.Warmup or (corner == "A" and C.SingletA or C.SingletB),
		Trim = (not onMat) and C.WarmupTrim or (corner == "A" and C.TrimA or C.TrimB),
		Anklet = (not onMat) and C.Warmup or (corner == "A" and C.AnkleA or C.AnkleB),
		Shoe = C.Shoe,
		Headgear = C.Headgear,
		Eye = Color3.fromRGB(20, 20, 20),
		Hair = Color3.fromRGB(45, 32, 22),
	}
end

-- слот цвета части тела (детали хранят слот в атрибуте Slot)
local BODY_SLOT = { Pelvis = "Singlet", Torso = "Singlet", FootL = "Shoe", FootR = "Shoe" }
local function slotOf(part)
	local slot = part:GetAttribute("Slot")
	if slot then
		return slot
	end
	local internal = Body.Internal[part.Name]
	if internal then
		return BODY_SLOT[internal] or "Skin"
	end
	return nil -- свои детали (полоски судьи и т.п.) не перекрашиваем
end

function Visuals:Add(model)
	if self.ws[model] or not model:IsA("Model") then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5)
	if not root then
		return
	end
	local body = Body.Bind(model)
	if not body.ok then
		warn("[Visuals] у модели нет R15-суставов (Motor6D), поза не ставится:", model:GetFullName())
	end
	local e = {
		model = model,
		root = root,
		body = body,
		parts = body.parts,
		list = body.list,
		anim = Animator.new(),
		feet = { L = {}, R = {} },
		vel = Vector3.zero,
		lastPos = root.Position,
		visPos = root.Position,
		phase = math.random() * 10,
		isLocal = (model == self.player.Character),
		controlled = false,
		m = 0.5,
		glow = false,
		tracks = {}, -- слот -> AnimationTrack (свои анимации)
	}
	self.ws[model] = e
	local function recolor()
		local pal = palette(model)
		for _, p in ipairs(e.list) do
			local slot = slotOf(p)
			if slot and pal[slot] then
				p.Color = pal[slot]
			end
		end
		e.skin = pal.Skin
	end
	recolor()
	model:GetAttributeChangedSignal("Corner"):Connect(recolor)
	model:GetAttributeChangedSignal("Wrestler"):Connect(recolor)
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
		for _, tr in pairs(e.tracks) do
			tr:Stop(0)
		end
		Body.Release(e.body)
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

-- Состояние позиции, в которой сейчас борец (для камеры и HUD)
function Visuals:StateOf(model)
	local id = model and model:GetAttribute("MatchId")
	local v = id and self.vs[id]
	if not v then
		return "Neutral", nil
	end
	local role = nil
	if v.o == model then
		role = "o"
	elseif v.d == model then
		role = "d"
	end
	return v.state, role, v
end

------------------------------------------------------------------------------------------
-- Подсветка рук (тянется к шее / держит захват) — чтобы хендфайт было видно
------------------------------------------------------------------------------------------
function Visuals:SetGlow(e, color)
	if e.glow == color then
		return
	end
	e.glow = color
	for _, n in ipairs({ "HandL", "HandR" }) do
		local p = e.parts[n]
		if color then
			p.Material = Enum.Material.SmoothPlastic
			p.Color = color
		else
			p.Material = Enum.Material.SmoothPlastic
			p.Color = e.skin or p.Color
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

-- кольцо-эффект: копия шаблона ReplicatedStorage/FX/Ring
function Visuals:Ring()
	local fx = ReplicatedStorage:WaitForChild("FX")
	return fx:WaitForChild("Ring"):Clone()
end

function Visuals:Telegraph(e, color)
	if not Config.ShowTelegraph then
		return
	end
	if e.ring then
		e.ring:Destroy()
	end
	local ring = self:Ring()
	ring.Name = "Telegraph"
	ring.Color = color or Color3.fromRGB(235, 225, 200)
	ring.Transparency = 0.55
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

function Visuals:Dust(pos)
	local ring = self:Ring()
	ring.Name = "Dust"
	ring.Color = Color3.fromRGB(240, 235, 225)
	ring.Transparency = 0.35
	ring.Size = V(0.05, 1.5, 1.5)
	ring.CFrame = CFrame.new(V(pos.X, pos.Y + 0.06, pos.Z)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = self.folder
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = V(0.05, 7, 7),
		Transparency = 1,
	}):Play()
	task.delay(0.5, function()
		ring:Destroy()
	end)
end

-- «Полёт»: тело летит по дуге и приземляется (бросок, возврат на ковёр)
function Visuals:StartFlight(model, dur, h, now)
	local e = self.ws[model]
	if not e then
		return
	end
	e.flight = { t0 = now, dur = dur or 0.55, h = h or 1.2, start = e.anim.parts.Pelvis }
	task.delay(dur or 0.55, function()
		self:Play("Slam", 0.75)
		self.lastSlam = Net.Now()
		local p = e.anim.parts.Pelvis
		if p then
			self:Dust(V(p.Position.X, (e.anim.rootCF and e.anim.rootCF.Position.Y or p.Position.Y - 0.6), p.Position.Z))
		end
	end)
end

local function blendEntry(e, now, blend)
	if not e then
		return
	end
	e.pred = nil
	if e.anim.track then
		e.anim:Stop(now, blend)
	else
		e.anim:Blend(now, blend)
	end
end

function Visuals:OnEvent(ev)
	local now = Net.Now()
	local t = ev.type
	if t == "Act" then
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
		elseif ev.a == "Fake" then
			self:Play("Swoosh", 1.35)
		elseif ev.a == "Sprawl" or ev.a == "Snap" then
			self:Play("Swoosh", 1.2)
		elseif ev.a == "Parry" or ev.a == "Clear" then
			self:Play("Slap")
		end
	elseif t == "Pos" then
		local v = self:VS(ev.m)
		if ev.state == "Stopped" and not ev.ready then
			v.stopped = true
			return
		end
		v.stopped = false
		v.state = ev.state
		v.o, v.d = ev.o, ev.d
		v.sub, v.kind, v.anchor = ev.sub, ev.kind, ev.anchor
		local tr = ev.trans or {}
		local eo, ed = self.ws[ev.o], self.ws[ev.d]
		if tr.seq and Anims.Seq[tr.seq] then
			local s = Anims.Seq[tr.seq]
			local ea, edd = self.ws[tr.A], self.ws[tr.D]
			if ea then
				ea.pred = nil
				ea.anim:Play(tr.seq, s.A, ev.t0, 1, ev.anchor, now, 0.12)
			end
			if edd then
				edd.pred = nil
				edd.anim:Play(tr.seq, s.D, ev.t0, 1, ev.anchor, now, 0.12)
			end
			local slamAt = (tr.seq == "GoBehind") and 0.35 or 0.75
			task.delay(math.max(0, ev.t0 + slamAt - now), function()
				self:Play("Slam", 0.8)
				self.lastSlam = Net.Now()
			end)
		else
			local blend = tr.blend or 0.25
			blendEntry(eo, now, blend)
			blendEntry(ed, now, blend)
			if tr.flight then
				self:StartFlight(tr.flight, tr.dur, tr.h, now)
			end
			if ev.state == "Front" then
				self:Play("Slam", 1.3)
				self.lastSlam = now
			end
		end
	elseif t == "Sub" then
		local v = self:VS(ev.m)
		v.sub = ev.sub
		blendEntry(self.ws[v.o], now, 0.3)
		blendEntry(self.ws[v.d], now, 0.3)
		if ev.flight then
			self:StartFlight(ev.flight, ev.dur, ev.h, now)
		elseif ev.move == "Breakdown" or ev.move == "Chopped" then
			self:Play("Slam", 1.15)
			self.lastSlam = now
		end
	elseif t == "Neutral" then
		local v = self:VS(ev.m)
		v.state = "Neutral"
		v.stopped = false
		v.o, v.d = nil, nil
		for _, m in ipairs(ev.ws or {}) do
			blendEntry(self.ws[m], now, ev.ready and 0.05 or 0.35)
		end
	elseif t == "Mv" then
		local e = self.ws[ev.w]
		if e then
			e.pulse = { t0 = now, ok = ev.ok }
			self:Play(ev.ok and "Slap" or "Swoosh", ev.ok and 1 or 1.5)
		end
	elseif t == "Reject" then
		self:CancelLocal(self.player.Character)
	elseif t == "Fx" and ev.kind == "score" then
		self:Play("Score", 1)
	elseif t == "Ref" then
		self.referee:OnEvent(ev)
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

local function AT(part, x, y, z, fb)
	return { part = part, o = V(x, y, z), fb = fb }
end

-- Процедурная базовая поза в стойке
-- поза вне ковра: стоит прямо, руки свободно, при ходьбе машет руками
local function lobbyPose(e, rootCF, now)
	local b = Pose.Copy(Stances.P.Raised)
	local lv = rootCF:VectorToObjectSpace(e.vel)
	local fwd = -lv.Z
	local speed = e.vel.Magnitude
	local k = math.clamp(speed / 16, 0, 1)
	local sw = math.sin(now * (5 + speed * 0.35) + e.phase)
	b.hip = b.hip + V(0, -k * 0.06 + math.abs(sw) * k * 0.05, 0)
	b.hipRot = b.hipRot + V(math.clamp(fwd, -16, 16) * 0.5, 0, 0)
	b.chest = b.chest + V(k * 4 + math.sin(now * 1.6 + e.phase) * 0.8, sw * k * 6, 0)
	b.handL = b.handL + V(0, 0.05 * k, sw * 0.55 * k)
	b.handR = b.handR + V(0, 0.05 * k, -sw * 0.55 * k)
	return b
end

function Visuals:BuildBase(e, rootCF, oppE, now)
	local model = e.model
	if model:GetAttribute("Wrestler") ~= true then
		return lobbyPose(e, rootCF, now), false
	end
	local hold = model:GetAttribute("Hold") or ""
	if hold == "SprawlHold" then
		return Pose.Copy(Anims.Poses.SprawlFull), true
	elseif hold == "BlockHold" then
		return Pose.Copy(Anims.Poses.DownblockFull), true
	end
	local b = Pose.Copy(STANCE)
	local lv = rootCF:VectorToObjectSpace(e.vel)
	local fwd, side = -lv.Z, lv.X
	local speed = e.vel.Magnitude
	-- уставший — ниже и тяжелее дышит
	local stam = (model:GetAttribute("Stamina") or 100) / 100
	b.hip = b.hip + V(0, -math.min(speed, 9) * 0.02 - (1 - stam) * 0.12, 0)
	b.hipRot = b.hipRot + V(math.clamp(fwd, -9, 9) * 0.9, 0, math.clamp(side, -9, 9) * 1.4)
	b.chest = b.chest + V(math.sin(now * (2.2 + (1 - stam) * 3) + e.phase) * (1.6 + (1 - stam) * 3), 0, 0)
	local grip = model:GetAttribute("Grip") or ""
	if oppE then
		local d = (oppE.visPos - e.visPos)
		local dist = V(d.X, 0, d.Z).Magnitude
		if dist < 7.5 then
			local p = now * 3 + e.phase
			local reachF = math.clamp(dist * 0.5 + 0.1, 1.35, 2.0)
			b.handR = V(0.3 + math.sin(p * 1.3) * 0.08, 2.6 + math.sin(p * 2.1) * 0.09, reachF + math.sin(p * 1.7) * 0.13)
			b.handL = V(-0.66 + math.sin(p * 1.1 + 1) * 0.08, 2.72 + math.sin(p * 1.9 + 2) * 0.09, reachF - 0.18 + math.sin(p * 1.5 + 3) * 0.13)
		end
		if grip == "Collar" then
			b.handR = AT("Head", 0.05, -0.45, 0.45, V(0.3, 3.3, 2.4))
			b.elbowR = V(1, -0.3, -0.4)
			b.chest = b.chest + V(4, -14, 0)
			b.hip = b.hip + V(0, 0, 0.1)
		elseif grip == "Wrist" then
			-- контроль запястья: обе руки на его правом запястье, тянем вниз
			b.handL = AT("LowerArmR", 0, -0.35, 0, V(-0.2, 2.2, 1.6))
			b.handR = AT("LowerArmR", 0, -0.05, 0, V(0.2, 2.3, 1.6))
			b.chest = b.chest + V(10, 8, 0)
			b.hip = b.hip + V(0, -0.1, -0.1)
		end
		local og = oppE.model:GetAttribute("Grip") or ""
		if og == "Collar" then
			b.head = b.head + V(12, 0, 6)
			b.chest = b.chest + V(6, 0, 0)
			b.handL = AT("LowerArmR", 0, 0.1, 0, V(-0.3, 2.8, 1.6))
		elseif og == "Wrist" then
			-- мою правую руку держат: она тянется к нему и вниз
			b.handR = AT("HandL", 0.0, 0.1, 0.0, V(0.3, 2.2, 1.8))
			b.chest = b.chest + V(8, -10, 0)
		end
	end
	-- устал: голова вниз, плечи «висят», руки опускаются (видно и сопернику)
	local tired = math.clamp((Config.Stamina.Tired / 100 - stam) / (Config.Stamina.Tired / 100), 0, 1)
	if model:GetAttribute("Exhausted") then
		tired = 1
	end
	if tired > 0 and grip == "" then
		b.head = b.head + V(14 * tired, 0, 0)
		b.chest = b.chest + V(7 * tired, 0, 0)
		if b.handL then
			b.handL = b.handL + V(0, -0.45 * tired, -0.25 * tired)
		end
		if b.handR then
			b.handR = b.handR + V(0, -0.45 * tired, -0.25 * tired)
		end
	end
	return b, false
end

-- Процедурная работа ног: ступня стоит, пока не «отстанет», потом делает шаг-дугу.
function Visuals:StepFeetGeneric(e, rootCF, now, dt, locL, locR)
	local vel = e.vel3 or e.vel or Vector3.zero
	local speed = vel.Magnitude
	local lead = vel * 0.12
	local ground = rootCF.Position.Y
	local out = {}
	local errs = {}
	local locs = { L = locL or STANCE.footL, R = locR or STANCE.footR }
	for _, side in ipairs({ "L", "R" }) do
		local f = e.feet[side]
		local loc = locs[side]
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
				f.to = desired
			end
		end
		errs[side] = (V(f.pos.X, 0, f.pos.Z) - V(desired.X, 0, desired.Z)).Magnitude
	end
	local L, R = e.feet.L, e.feet.R
	if not L.stepping and not R.stepping then
		local side = (errs.L > errs.R) and "L" or "R"
		if errs[side] > 0.42 then
			local f = e.feet[side]
			f.stepping = true
			f.from = f.pos
			f.to = f.desired
			f.t0 = now
			f.dur = math.clamp(0.2 - speed * 0.009, 0.11, 0.2)
		end
	elseif (errs.L > 1.3 and not L.stepping) or (errs.R > 1.3 and not R.stepping) then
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
			out[side] = f.from:Lerp(f.to, s) + V(0, math.sin(a * math.pi) * 0.28, 0)
		else
			out[side] = V(f.pos.X, ground + locs[side].Y, f.pos.Z)
		end
	end
	return out
end

function Visuals:StepFeet(e, rootCF, now, dt)
	return self:StepFeetGeneric(e, rootCF, now, dt, STANCE.footL, STANCE.footR)
end

-- Применить «полёт»: всё тело — жёстко по дуге от точки отрыва к месту приземления
local function applyFlight(e, now)
	local fl = e.flight
	local parts = e.anim.parts
	local endP = parts.Pelvis
	if not fl or not endP or not fl.start then
		e.flight = nil
		return
	end
	local a = (now - fl.t0) / fl.dur
	if a >= 1 then
		e.flight = nil
		return
	end
	a = math.clamp(a, 0, 1)
	local s = a * a * (3 - 2 * a)
	local p = fl.start:Lerp(endP, s) + V(0, fl.h * math.sin(a * math.pi), 0)
	local xf = p * endP:Inverse()
	for k, cf in pairs(parts) do
		if typeof(cf) == "CFrame" then
			parts[k] = xf * cf
		end
	end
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
	local myChar = self.player.Character
	-- 1) корни, скорость, позиция
	for _, e in ipairs(entries) do
		e.isLocal = (e.model == myChar)
		local rp = e.root.Position
		local inst = (rp - e.lastPos) / math.max(dt, 1 / 240)
		e.lastPos = rp
		inst = V(inst.X, 0, inst.Z)
		if inst.Magnitude > 40 then
			inst = Vector3.zero
			e.visPos = rp
		end
		e.vel = e.vel:Lerp(inst, 1 - math.exp(-14 * dt))
		if e.isLocal and not e.root.Anchored then
			e.visPos = rp
		else
			e.visPos = e.visPos:Lerp(rp, 1 - math.exp(-20 * dt))
			if (e.visPos - rp).Magnitude > 6 then
				e.visPos = rp
			end
		end
		e.physRoot = groundCF(e.visPos - V(0, G, 0), e.root.CFrame.LookVector)
		e.oppModel = self:Opponent(e.model)
		local id = e.model:GetAttribute("MatchId")
		local f = self:Folder(id)
		local v = id and self.vs[id]
		local state = v and v.state or "Neutral"
		e.info = nil
		if v and POSITIONAL[state] then
			local role = (v.o == e.model) and "o" or ((v.d == e.model) and "d" or nil)
			if role then
				local target = f and f:GetAttribute("Meter") or 0.5
				e.m = e.m + (target - e.m) * (1 - math.exp(-10 * dt))
				e.info = {
					state = state,
					role = role,
					sub = v.sub,
					kind = (f and f:GetAttribute("Kind") ~= "" and f:GetAttribute("Kind")) or v.kind,
					m = e.m,
					sway = f and Slider.Lean(Slider.FromFolder(f, now), now) or 0,
					hold = e.model:GetAttribute("Hold") or "",
				}
			end
		else
			e.m = f and (f:GetAttribute("Meter") or 0.5) or 0.5
		end
		-- безопасность: «висящий» клип без ответа сервера
		local tr = e.anim.track
		if tr and not tr.anchor and tr.anim.hold and e.anim:TrackTime(now) > tr.anim.dur + 1.2 then
			e.anim:Stop(now, 0.2)
		end
		-- связка закончилась, а следующая позиция ещё не пришла — держим последний кадр
		if tr and tr.anchor and e.info and e.anim:TrackTime(now) > tr.anim.dur + 0.1 then
			e.anim:Stop(now, 0.15)
		end
		-- руки больше не подсвечиваются: хват видно по позе, а хваты подписаны в интерфейсе
	end
	for _, e in ipairs(entries) do
		local oppE = e.oppModel and self.ws[e.oppModel] or nil
		e.oppE = oppE
		local holdPose = false
		if not e.info then
			e.base, holdPose = self:BuildBase(e, e.physRoot, oppE, now)
			-- в удерживаемом спроуле клип спроула не нужен — поза держится сама
			local tr = e.anim.track
			if holdPose and tr and (tr.name == "Sprawl" or tr.name == "Downblock") and e.anim:TrackTime(now) > 0.12 then
				e.anim:Stop(now, 0.1)
			end
		end
		local tr = e.anim.track
		local controlled = (e.info ~= nil) or holdPose
			or (tr ~= nil and (tr.anchor ~= nil or tr.anim.keys.footL ~= nil or tr.anim.keys.footR ~= nil))
		if e.controlled and not controlled then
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
			e.feetWorld = nil
			if not e.info and not holdPose then
				local out = {}
				for _, side in ipairs({ "L", "R" }) do
					out[side] = e.feet[side].pos or (e.physRoot * V(0, 0.3, 0))
				end
				e.feetWorld = out
			end
		else
			e.feetWorld = self:StepFeet(e, e.physRoot, now, dt)
		end
	end
	-- 2) поза: два прохода, чтобы руки точно цеплялись за соперника в этом же кадре
	for pass = 1, 2 do
		for _, e in ipairs(entries) do
			local oppParts = e.oppE and e.oppE.anim.parts or nil
			local lookAt = oppParts and oppParts.Head and oppParts.Head.Position or nil
			if e.info then
				e.base = Stances.Get(e.info, e.physRoot, oppParts)
				-- «рывок» при приёме в позиции
				if e.pulse and now - e.pulse.t0 < 0.25 then
					local k = math.sin((now - e.pulse.t0) / 0.25 * math.pi) * (e.pulse.ok and 10 or 5)
					e.base.chest = (e.base.chest or V(0, 0, 0)) + V(k, 0, 0)
				end
			end
			e.anim:Evaluate(now, e.physRoot, e.base, e.feetWorld, oppParts, lookAt)
		end
	end
	-- 3) применяем: своя анимация из слота (Animator) или процедурная поза (Motor6D.Transform)
	for _, e in ipairs(entries) do
		if e.flight then
			applyFlight(e, now)
		end
		if not self:SlotAnim(e) then
			Body.Apply(e.body, e.anim.parts, e.root.CFrame)
		end
	end
	self.referee:Update(dt, now)
end

-- Своя анимация для текущей ситуации (ReplicatedStorage/Animations). true — телом управляет Animator.
function Visuals:SlotAnim(e)
	local tr = e.anim.track
	local onMat = e.model:GetAttribute("Wrestler") == true
	local slot = AnimSlots.Pick(tr and tr.name or nil, e.info ~= nil, onMat, e.model:GetAttribute("Grip"))
	local anim = AnimSlots.Get(slot)
	local playing = nil
	if anim then
		local track = e.tracks[slot]
		if not track then
			local hum = e.model:FindFirstChildOfClass("Humanoid")
			local animator = hum and hum:FindFirstChildOfClass("Animator")
			if animator then
				local ok, t = pcall(function()
					return animator:LoadAnimation(anim)
				end)
				if ok and t then
					t.Looped = anim:GetAttribute("Loop") == true
					t.Priority = Enum.AnimationPriority.Action
					e.tracks[slot] = t
					track = t
				end
			end
		end
		if track then
			-- разовый приём играем один раз на каждый запуск клипа; цикл — пока ситуация длится
			local key = tr or slot
			if track.IsPlaying then
				playing = slot
			elseif track.Looped or e.slotKey ~= key then
				Body.Release(e.body)
				track:Play(0.12, 1, anim:GetAttribute("Speed") or 1)
				e.slotKey = key
				playing = slot
			end
		end
	end
	for s, t in pairs(e.tracks) do
		if s ~= playing and t.IsPlaying then
			t:Stop(0.15)
		end
	end
	return playing ~= nil
end

-- После шага Animator (PreSimulation): вернуть наши Transform, чтобы он их не сбросил
function Visuals:Reapply()
	for _, e in pairs(self.ws) do
		if e.body.xf and next(e.body.xf) then
			Body.Reapply(e.body)
		end
	end
	self.referee:Reapply()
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
