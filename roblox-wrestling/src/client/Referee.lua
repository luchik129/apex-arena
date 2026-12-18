--!nonstrict
-- Судья на каждом ковре (только визуально, на клиенте; жесты приходят с сервера).
-- Двигается как настоящий рефери: в стойке — сбоку от борцов, на линии, перпендикулярной
-- им, ближе к центру ковра (чтобы видеть обоих и не мешать); в клинче — пригибается;
-- в партере — сбоку-спереди от нижнего; когда соперник на спине — опускается к лопаткам
-- и считает ниар-фолл махами руки; туше — хлопок по ковру; в конце поднимает руку победителя.
-- Носит красный браслет на левом запястье и зелёный на правом: очки показывает рукой
-- цвета набравшего (красный — угол A, зелёный — угол B).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Rig = require(Shared:WaitForChild("Rig"))
local Pose = require(Shared:WaitForChild("Pose"))
local Stances = require(Shared:WaitForChild("Stances"))
local Animator = require(Shared:WaitForChild("Animator"))
local Net = require(Shared:WaitForChild("Net"))

local V = Vector3.new
local S = Stances.P

local Referee = {}
Referee.__index = Referee

-- дополнительные детали судьи: полоски на рубашке и браслеты
local EXTRAS = {
	{ "StripeF1", "Torso", V(0.16, 1.58, 1.02), CFrame.new(-0.55, 0, 0) },
	{ "StripeF2", "Torso", V(0.16, 1.58, 1.02), CFrame.new(0, 0, 0) },
	{ "StripeF3", "Torso", V(0.16, 1.58, 1.02), CFrame.new(0.55, 0, 0) },
	{ "StripeP1", "Pelvis", V(0.16, 0.2, 0.92), CFrame.new(-0.4, 0.3, 0) },
	{ "StripeP2", "Pelvis", V(0.16, 0.2, 0.92), CFrame.new(0.4, 0.3, 0) },
	{ "BandL", "LowerArmL", V(0.5, 0.22, 0.5), CFrame.new(0, -0.35, 0) },
	{ "BandR", "LowerArmR", V(0.5, 0.22, 0.5), CFrame.new(0, -0.35, 0) },
	{ "Whistle", "Head", V(0.14, 0.14, 0.3), CFrame.new(0.15, -0.42, -0.62) },
}

local function flat(v)
	return V(v.X, 0, v.Z)
end

function Referee.new(visuals)
	local self = setmetatable({}, Referee)
	self.visuals = visuals
	self.refs = {}
	local s = Instance.new("Sound")
	s.SoundId = Config.Sounds.Whistle
	s.Volume = 0.6
	s.Parent = SoundService
	self.whistle = s
	return self
end

function Referee:Whistle(long)
	local s = self.whistle
	s.PlaybackSpeed = (Config.Sounds.WhistlePitch or 1) * (long and 0.92 or 1)
	SoundService:PlayLocalSound(s)
	if long then
		task.delay(0.12, function()
			SoundService:PlayLocalSound(s)
		end)
	end
end

function Referee:Make(id)
	local C = Config.Colors
	local pal = {
		Skin = C.Skin[2], Singlet = C.RefShirt, Trim = C.RefStripe, Shoe = C.Shoe,
		Headgear = C.Skin[2], Anklet = C.RefPants, Eye = Color3.fromRGB(20, 20, 20), Hair = Color3.fromRGB(30, 30, 30),
	}
	local model, parts, list = Rig.Build("Referee" .. id, pal)
	for _, n in ipairs({ "UpperLegL", "UpperLegR", "LowerLegL", "LowerLegR", "ShortL", "ShortR" }) do
		parts[n].Color = C.RefPants
	end
	for _, n in ipairs({ "UpperArmL", "UpperArmR", "Chest", "StrapL", "StrapR", "Stripe" }) do
		parts[n].Color = C.RefShirt
	end
	for _, n in ipairs({ "EarL", "EarR", "Strap", "ChinStrap", "Anklet" }) do
		parts[n].Transparency = 1
	end
	local extras = {}
	for _, d in ipairs(EXTRAS) do
		local p = Instance.new("Part")
		p.Name = d[1]
		p.Size = d[3]
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.SmoothPlastic
		if d[1] == "BandL" then
			p.Color = C.AnkleA
		elseif d[1] == "BandR" then
			p.Color = C.AnkleB
		elseif d[1] == "Whistle" then
			p.Color = Color3.fromRGB(200, 200, 210)
			p.Material = Enum.Material.Metal
		else
			p.Color = C.RefStripe
		end
		p.Parent = model
		table.insert(list, p)
		extras[d[1]] = p
	end
	model.Parent = self.visuals.folder

	-- табличка над головой: очки, счёт ниар-фолла, «STALLING» и т.п.
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 60)
	bb.StudsOffset = V(0, 3.2, 0)
	bb.AlwaysOnTop = false
	bb.Enabled = false -- всё важное показывает интерфейс; над судьёй ничего не висит
	bb.Adornee = parts.Head
	bb.Parent = model
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Font = Enum.Font.GothamBlack
	tl.TextScaled = true
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.TextStrokeTransparency = 0.2
	tl.Text = ""
	tl.Parent = bb
	local r = {
		id = id,
		model = model,
		parts = parts,
		list = list,
		extras = extras,
		anim = Animator.new(),
		pos = nil,
		vel = Vector3.zero,
		yaw = 0,
		side = 1,
		posture = "RefStand",
		feet = { L = {}, R = {} },
		gesture = nil,
		label = tl,
		labelUntil = 0,
	}
	self.refs[id] = r
	return r
end

function Referee:Label(r, text, color, dur)
	r.label.Text = text
	r.label.TextColor3 = color or Color3.new(1, 1, 1)
	r.labelUntil = Net.Now() + (dur or 1.6)
end

local function cornerColor(c)
	return (c == "A") and Config.Colors.AnkleA or Config.Colors.AnkleB
end

function Referee:OnEvent(ev)
	local r = self.refs[ev.m]
	if not r then
		return
	end
	local now = Net.Now()
	local g = ev.g
	if g == "Count" then
		r.counting = { t0 = ev.t0 or now, c = ev.c }
		return
	elseif g == "CountEnd" then
		r.counting = nil
		return
	end
	r.gesture = { g = g, t0 = now, c = ev.c, pts = ev.pts, n = ev.n }
	if g == "Start" then
		self:Whistle(false)
	elseif g == "Stop" or g == "OOB" or g == "Stalemate" or g == "Period" then
		self:Whistle(g == "Period")
		if g == "OOB" then
			self:Label(r, "OUT OF BOUNDS", nil, 1.4)
		elseif g == "Stalemate" then
			self:Label(r, "STALEMATE", nil, 1.4)
		end
	elseif g == "Points" then
		local what = ({ TD = "TAKEDOWN", E = "ESCAPE", R = "REVERSAL", NF = "NEAR FALL", P = "PENALTY" })[ev.what] or ""
		self:Label(r, "+" .. tostring(ev.pts or 0) .. "  " .. what, cornerColor(ev.c), 1.8)
	elseif g == "Stall" then
		self:Whistle(false)
		self:Label(r, (ev.n == 1) and "STALLING — WARNING" or "STALLING", cornerColor(ev.c), 1.8)
	elseif g == "Fall" then
		self:Whistle(true)
		self:Label(r, "FALL!", cornerColor(ev.c), 3)
	elseif g == "Winner" then
		self:Label(r, "WINNER", cornerColor(ev.c), 5)
	end
end

-- найти визуальные записи борцов этого ковра
function Referee:Wrestlers(id)
	local a, b
	for model, e in pairs(self.visuals.ws) do
		if model:GetAttribute("MatchId") == id then
			if model:GetAttribute("Corner") == "A" then
				a = e
			else
				b = e
			end
		end
	end
	return a, b
end

local function rootPos(e)
	local cf = e.anim.rootCF or e.physRoot
	return cf and cf.Position or e.visPos
end

-- Куда встать и в какой позе
function Referee:Target(r, id, now)
	local a, b = self:Wrestlers(id)
	if not a or not b then
		return nil
	end
	local vs = self.visuals.vs[id] or { state = "Neutral" }
	local folder = self.visuals:Folder(id)
	local center = folder and folder:GetAttribute("Center") or V(0, 0, 0)
	local pa, pb = rootPos(a), rootPos(b)
	local mid = (pa + pb) / 2
	local ground = mid.Y
	local st = vs.state
	local posture = "RefStand"
	local target
	local look = mid
	if st == "Mat" or st == "Exposure" then
		local de = self.visuals.ws[vs.d]
		local dcf = de and (de.anim.rootCF or de.physRoot)
		if dcf then
			if st == "Exposure" then
				target = (dcf * CFrame.new(-2.3, 0, -2.6)).Position
				posture = r.counting and "RefProne" or "RefKneel"
				look = (dcf * CFrame.new(0, 0, -1.0)).Position
			else
				target = (dcf * CFrame.new(-3.6, 0, -2.6)).Position
				posture = "RefCrouch"
				look = (dcf * CFrame.new(0.6, 0, -0.5)).Position
			end
		end
	elseif st == "Over" then
		local c = V(center.X, ground, center.Z)
		target = c + V(0, 0, 0.9)
		look = c + V(0, 0, -4)
	end
	if not target then
		-- стойка/клинч: перпендикулярно линии борцов, с той стороны, что ближе к центру ковра
		local line = flat(pb - pa)
		if line.Magnitude < 0.1 then
			line = V(1, 0, 0)
		end
		local perp = line.Unit:Cross(Vector3.yAxis)
		local c = V(center.X, ground, center.Z)
		local dist = (st == "Neutral") and 8.5 or 6
		local s1 = mid + perp * dist
		local s2 = mid - perp * dist
		local better = ((s1 - c).Magnitude < (s2 - c).Magnitude) and 1 or -1
		if better ~= r.side and math.abs((s1 - c).Magnitude - (s2 - c).Magnitude) > 6 then
			r.side = better
		end
		target = mid + perp * dist * r.side
		posture = (st == "Leg" or st == "Front" or st == "Trans") and "RefCrouch" or "RefStand"
		-- не выходить далеко за круг
		local fromC = flat(target - c)
		local lim = Config.Mat.CircleDiameter / 2 + 1.5
		if fromC.Magnitude > lim then
			target = c + fromC.Unit * lim
		end
	end
	-- не наступать на борцов (в конце матча он стоит между ними и держит руку победителя)
	for _, p in ipairs((st == "Over") and {} or { pa, pb }) do
		local d = flat(target - p)
		if d.Magnitude < 3.2 then
			target = p + (d.Magnitude > 0.05 and d.Unit or V(1, 0, 0)) * 3.2
		end
	end
	return V(target.X, ground, target.Z), posture, look, a, b
end

-- Жест: перекрыть руки (локальные точки) / указать на мировую точку
function Referee:GesturePose(r, base, now, a, b, vs)
	local G = r.gesture
	local pseudo = {}
	if r.counting then
		-- ниар-фолл: мах рукой цвета атакующего каждую секунду
		local ph = ((now - r.counting.t0) % 1)
		local up = V(1.0, 4.4, 0.5)
		local down = V(1.25, 2.0, 1.1)
		local hand = (ph < 0.5) and up:Lerp(down, ph * 2) or down:Lerp(up, (ph - 0.5) * 2)
		if r.counting.c == "A" then
			base.handL = V(-hand.X, hand.Y, hand.Z)
		else
			base.handR = hand
		end
		local secs = math.floor(now - r.counting.t0)
		r.label.Text = tostring(secs)
		r.label.TextColor3 = cornerColor(r.counting.c)
		r.labelUntil = now + 0.3
	end
	if not G then
		return pseudo
	end
	local t = now - G.t0
	local g = G.g
	if g == "Start" then
		if t < 0.35 then
			base.handR = V(0.6, 5.1, 0.6)
			base.handL = V(-0.25, 3.95, 0.5) -- свисток у рта
		elseif t < 0.7 then
			base.handR = V(0.6, 5.1, 0.6):Lerp(V(0.9, 2.4, 1.3), (t - 0.35) / 0.35)
		else
			r.gesture = nil
		end
	elseif g == "Ready" or g == "ReadyMat" then
		if t < 1.2 then
			base.handR = V(0.7, 4.3, 1.5)
		else
			r.gesture = nil
		end
	elseif g == "Stop" or g == "OOB" or g == "Stalemate" or g == "Period" then
		if t < 0.3 then
			base.handR = V(0.25, 3.95, 0.5)
		elseif t < 1.3 then
			base.handL = V(-0.55, 5.0, 0.45)
			base.handR = V(0.55, 5.0, 0.45)
			if g == "OOB" then
				base.handR = V(1.8, 3.5, 0.6)
			end
		else
			r.gesture = nil
		end
	elseif g == "Points" then
		if t < 1.7 then
			local lift = math.min(1, t / 0.2)
			local p = V(1.55, 3.0 + 1.9 * lift, 0.5)
			if G.c == "A" then
				base.handL = V(-p.X, p.Y, p.Z)
			else
				base.handR = p
			end
		else
			r.gesture = nil
		end
	elseif g == "Stall" then
		local who = (G.c == "A") and a or b
		if t < 1.6 and who then
			local hp = rootPos(who) + V(0, 2, 0)
			pseudo.Point = CFrame.new(hp)
			local hand = { part = "Point", o = Vector3.zero, fb = V(1.6, 3.2, 1.0) }
			if G.c == "A" then
				base.handL = hand
			else
				base.handR = hand
			end
		else
			r.gesture = nil
		end
	elseif g == "Fall" then
		if t < 1.6 then
			local slap = (t > 0.45 and t < 0.6) and 0.27 or 1.2
			base.handR = V(0.5, slap, 1.0)
		else
			r.gesture = nil
		end
	elseif g == "Winner" then
		local win = (G.c == "A") and a or b
		local hcf = win and win.anim.parts and win.anim.parts.HandR
		if hcf then
			pseudo.Win = hcf
			local hand = { part = "Win", o = V(0, 0.25, 0), fb = V(1.0, 4.6, 0.3) }
			if G.c == "A" then
				base.handL = hand
			else
				base.handR = hand
			end
		end
		if t > 6 then
			r.gesture = nil
		end
	end
	return pseudo
end

-- полупрозрачность судьи, когда он перекрывает камеру
function Referee:SetFade(id, alpha)
	local r = id and self.refs[id]
	if not r or r.fade == alpha then
		return
	end
	r.fade = alpha
	for _, p in ipairs(r.list) do
		p.LocalTransparencyModifier = alpha
	end
end

-- где сейчас судья (для камеры)
function Referee:Position(id)
	local r = id and self.refs[id]
	return r and r.pos or nil
end

function Referee:Update(dt, now, partsOut, cfsOut)
	local matches = ReplicatedStorage:FindFirstChild("Matches")
	local alive = {}
	if matches then
		for _, f in ipairs(matches:GetChildren()) do
			local id = f:GetAttribute("MatchId")
			if id and (f:GetAttribute("NameA") or "") ~= "" and (f:GetAttribute("NameB") or "") ~= "" then
				alive[id] = true
				local r = self.refs[id] or self:Make(id)
				self:Step(r, dt, now, partsOut, cfsOut)
			end
		end
	end
	for id, r in pairs(self.refs) do
		if not alive[id] then
			r.model:Destroy()
			self.refs[id] = nil
		end
	end
end

function Referee:Step(r, dt, now, partsOut, cfsOut)
	local target, posture, look, a, b = self:Target(r, r.id, now)
	if not target then
		return
	end
	if not r.pos then
		r.pos = target
	end
	-- «ленивая» цель: судья не переминается за каждым шагом борцов, а переходит,
	-- только когда точка обзора заметно ушла (или он слишком близко к борцам / сменилась поза)
	local vsr = self.visuals.vs[r.id]
	local stName = vsr and vsr.state or "Neutral"
	local slack = (stName == "Neutral") and 5.0 or ((stName == "Trans" or stName == "Leg" or stName == "Front") and 3.0 or 1.6)
	local tooClose = false
	if a and b and r.goal and posture ~= "RefKneel" and posture ~= "RefProne" and stName ~= "Over" then
		for _, p in ipairs({ rootPos(a), rootPos(b) }) do
			if flat(r.goal and (r.goal - p) or Vector3.zero).Magnitude < 2.8 then
				tooClose = true
			end
		end
	end
	if not r.goal or flat(target - r.goal).Magnitude > slack or posture ~= r.goalPosture or tooClose then
		r.goal = target
		r.goalPosture = posture
	end
	target = V(r.goal.X, target.Y, r.goal.Z)
	-- движение: спокойный разгон/торможение к цели
	local to = flat(target - r.pos)
	local d = to.Magnitude
	local maxSpeed = (d > 8) and 11 or 6
	local desired = (d > 0.35) and to.Unit * math.min(maxSpeed, d * 1.8) or Vector3.zero
	local diff = desired - r.vel
	local step = 16 * dt
	if diff.Magnitude <= step then
		r.vel = desired
	else
		r.vel = r.vel + diff.Unit * step
	end
	r.pos = r.pos + r.vel * dt
	r.pos = V(r.pos.X, target.Y, r.pos.Z)
	-- взгляд на борцов
	local lf = flat(look - r.pos)
	if lf.Magnitude > 0.1 then
		local ty = math.atan2(-lf.X, -lf.Z)
		local dy = (ty - r.yaw + math.pi) % (2 * math.pi) - math.pi
		if math.abs(dy) > 0.12 or r.turning then
			-- поворачивается не постоянно, а когда отвернулся заметно
			r.turning = math.abs(dy) > 0.03
			r.yaw = r.yaw + dy * math.min(1, dt * 4)
		end
	end
	local rootCF = CFrame.new(r.pos) * CFrame.Angles(0, r.yaw, 0)
	if posture ~= r.posture then
		r.posture = posture
		r.anim:Blend(now, 0.35)
	end
	local base = Pose.Copy(S[posture] or S.RefStand)
	local vs = self.visuals.vs[r.id]
	local pseudo = self:GesturePose(r, base, now, a, b, vs)
	-- ноги: в стойке/полуприседе — шагают, на колене/лёжа — из позы
	local feetWorld = nil
	if posture == "RefStand" or posture == "RefCrouch" then
		r.vel3 = r.vel
		feetWorld = self.visuals:StepFeetGeneric(r, rootCF, now, dt, base.footL, base.footR)
	end
	local lookAt = (look or r.pos) + V(0, 1.5, 0)
	r.anim:Evaluate(now, rootCF, base, feetWorld, pseudo, lookAt)
	local solved = r.anim.parts
	for _, ex in ipairs(EXTRAS) do
		local pcf = solved[ex[2]]
		if pcf then
			solved[ex[1]] = pcf * ex[4]
		end
	end
	for _, p in ipairs(r.list) do
		local cf = solved[p.Name]
		if cf then
			table.insert(partsOut, p)
			table.insert(cfsOut, cf)
		end
	end
	if now > r.labelUntil and r.label.Text ~= "" then
		r.label.Text = ""
	end
end

return Referee
