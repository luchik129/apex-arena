--!nonstrict
-- Динамичная «спортивная» камера (как в волейболе/баскетболе на Roblox):
--  * 3-е лицо: близко, через плечо, всегда держит в кадре обоих борцов;
--    сама поворачивается за схваткой, на проходе ныряет ниже и «пинает» FOV;
--  * 1-е лицо: чуть позади глаз, широкий FOV, взгляд на грудь/руки соперника —
--    видно и свои руки, и его руки в хендфайте;
--  * в позициях (нога, захват головы) — камера сбоку на 3/4, видно обоих целиком;
--  * в партере и на спине — приподнятая камера сбоку от нижнего, видно, кто сверху;
--  * на тейкдаунах и бросках — кинематографичный облёт + тряска на ударе о ковёр;
--  * свайп/ПКМ слегка доворачивает камеру, отпустил — она возвращается сама.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Net = require(Shared:WaitForChild("Net"))

local CameraRig = {}
CameraRig.__index = CameraRig

local V = Vector3.new

local function flat(v)
	return V(v.X, 0, v.Z)
end

local function damp(a, b, k, dt)
	return a:Lerp(b, 1 - math.exp(-k * dt))
end

local function dampN(a, b, k, dt)
	return a + (b - a) * (1 - math.exp(-k * dt))
end

function CameraRig.new(visuals, input)
	local self = setmetatable({}, CameraRig)
	self.visuals = visuals
	self.input = input
	self.player = Players.LocalPlayer
	self.mode = "Third"
	self.pos = nil
	self.focus = nil
	self.fov = Config.Camera.BaseFov
	self.fovKick = 0
	self.manualYaw = 0
	self.manualPitch = 0
	self.shake = 0
	self.yaw = 0
	self.cine = nil -- {t0, until, anchor, side}
	self.rayParams = RaycastParams.new()
	self.rayParams.FilterType = Enum.RaycastFilterType.Exclude
	return self
end

function CameraRig:ToggleMode()
	self.mode = (self.mode == "Third") and "First" or "Third"
	self.headHidden = nil -- пересчитается в Update
	return self.mode
end

function CameraRig:Shake(amount)
	self.shake = math.max(self.shake, amount)
end

function CameraRig:Cinematic(t0, dur, anchor, slamAt, power)
	local now = Net.Now()
	self.cine = {
		t0 = t0,
		untilT = t0 + dur,
		anchor = anchor,
		side = self.posSide or 1,
	}
	if slamAt then
		task.delay(math.max(0, t0 + slamAt - now), function()
			self:Shake(power or 0.5)
		end)
	end
end

function CameraRig:OnEvent(ev)
	local char = self.player.Character
	if not char or char:GetAttribute("MatchId") ~= ev.m then
		return
	end
	if ev.type == "Act" then
		if Moves.Shots[ev.a] and (ev.w == char) then
			self.fovKick = Config.Camera.ShotFovKick
		elseif Moves.Shots[ev.a] then
			self.fovKick = Config.Camera.ShotFovKick * 0.5
		elseif ev.a == "Snapped" and ev.w == char then
			self:Shake(0.35)
		elseif ev.a == "Sprawl" then
			self:Shake(0.15)
		end
	elseif ev.type == "Pos" then
		local involved = (ev.o == char or ev.d == char)
		local tr = ev.trans or {}
		if not involved then
			return
		end
		if tr.seq then
			local seq = Moves.Sequences[tr.seq]
			local dur = seq and seq.dur or 1
			local scoring = string.sub(tr.seq, 1, 3) == "TD_" or tr.seq == "GoBehind"
			self:Cinematic(ev.t0, dur + 0.25, ev.anchor, scoring and ((tr.seq == "GoBehind") and 0.35 or 0.75) or 0.12, scoring and 0.6 or 0.3)
		elseif tr.flight then
			-- бросок: облёт на время полёта и сильная тряска на приземлении
			local dur = tr.dur or 0.6
			self:Cinematic(ev.t0, dur + 0.55, ev.anchor, dur, 0.85)
			self.fovKick = Config.Camera.ShotFovKick
		elseif ev.state == "Front" then
			self:Shake(0.3)
		elseif ev.state == "Over" then
			self.cine = nil
		end
	elseif ev.type == "Sub" then
		if ev.flight then
			self:Shake(0.2)
			task.delay(ev.dur or 0.5, function()
				self:Shake(0.7)
			end)
		elseif ev.move == "Breakdown" or ev.move == "Chopped" then
			self:Shake(0.35)
		end
	elseif ev.type == "Ref" and ev.g == "Fall" then
		self:Shake(0.5)
	elseif ev.type == "Neutral" then
		for _, m in ipairs(ev.ws or {}) do
			if m == char then
				self.cine = nil
			end
		end
	end
end

function CameraRig:Update(dt)
	local cam = workspace.CurrentCamera
	local char = self.player.Character
	if not char or char:GetAttribute("Wrestler") ~= true then
		if cam.CameraType == Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Custom
		end
		return
	end
	local pelvis = self.visuals:PartCF(char, "Pelvis")
	local headCF = self.visuals:PartCF(char, "Head")
	if not pelvis or not headCF then
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable
	local C = Config.Camera
	local now = Net.Now()

	local oppModel = self.visuals:Opponent(char)
	local oppPelvis = oppModel and self.visuals:PartCF(oppModel, "Pelvis")
	local oppHead = oppModel and self.visuals:PartCF(oppModel, "Head")
	local me = pelvis.Position
	local them = oppPelvis and oppPelvis.Position or (me + flat(pelvis.LookVector) * 4)

	-- ручной доворот (свайп/ПКМ) — пружиной возвращается
	local look = self.input:ConsumeLook()
	if look.Magnitude > 0 then
		self.manualYaw = math.clamp(self.manualYaw - look.X * 0.006, -C.MaxManualYaw, C.MaxManualYaw)
		self.manualPitch = math.clamp(self.manualPitch - look.Y * 0.004, -0.35, 0.5)
		self.manualHold = now + 0.8
	elseif not self.manualHold or now > self.manualHold then
		self.manualYaw = dampN(self.manualYaw, 0, C.ManualReturnSpeed, dt)
		self.manualPitch = dampN(self.manualPitch, 0, C.ManualReturnSpeed, dt)
	end

	self.fovKick = dampN(self.fovKick, 0, 5, dt)
	self.shake = dampN(self.shake, 0, 6, dt)

	local targetPos, targetFocus, fov
	local cine = self.cine
	if cine and (now > cine.untilT or now < cine.t0 - 1) then
		self.cine = nil
		cine = nil
	end

	local state, role, vs = self.visuals:StateOf(char)
	local positional = (state == "Leg" or state == "Front" or state == "Mat" or state == "Exposure" or state == "Trans")
	local mid = (me + them) / 2

	-- с какой стороны от линии борцов стоит камера (выбираем ближнюю, чтобы не было рывков)
	local line = flat(them - me)
	if line.Magnitude < 0.1 then
		line = flat(pelvis.LookVector)
	end
	line = line.Unit
	local perp = Vector3.yAxis:Cross(line) -- вправо от тебя, если смотреть на соперника
	-- сторона камеры: в позициях — напротив судьи (он не загораживает, как на ТВ),
	-- в нейтрали — та, где камера уже стоит (без рывков)
	local refPos = self.visuals.referee and self.visuals.referee:Position(char:GetAttribute("MatchId"))
	local wantSide = nil
	if (positional or cine) and refPos then
		local d = flat(refPos - mid):Dot(perp)
		if math.abs(d) > 0.8 then
			wantSide = (d > 0) and -1 or 1
		end
	elseif self.pos then
		local d = flat(self.pos - mid):Dot(perp)
		if math.abs(d) > 1.5 then
			wantSide = (d > 0) and 1 or -1
		end
	end
	if wantSide and wantSide ~= self.posSide then
		-- смена стороны, только если желание держится (гистерезис), чтобы не дёргать
		if self.sideWish ~= wantSide then
			self.sideWish = wantSide
			self.sideWishT = now
		end
		if not self.posSide or now - self.sideWishT > 0.35 then
			self.posSide = wantSide
		end
	else
		self.sideWish = nil
	end
	self.posSide = self.posSide or 1
	if cine then
		cine.side = self.posSide
	end

	-- в 1-м лице голову прячем только когда камера реально в голове
	local hideHead = (self.mode == "First" and not cine and not positional and state ~= "Over")
	if hideHead ~= self.headHidden then
		self.headHidden = hideHead
		self.visuals:SetFirstPerson(char, hideHead)
	end

	if hideHead then
		-- 1-е лицо: камера позади глаз и чуть выше, взгляд на грудь/руки соперника, широкий FOV
		local yawOnly = CFrame.lookAt(headCF.Position, headCF.Position + flat(headCF.LookVector) + V(0, 0, 0.0001))
		local eye = (yawOnly * CFrame.new(0, C.FirstPersonUp, C.FirstPersonBack)).Position
		local tgt
		if oppHead and oppPelvis then
			tgt = oppHead.Position:Lerp(oppPelvis.Position, C.FirstPersonAim)
		else
			tgt = eye + flat(headCF.LookVector) * 5 - V(0, 1, 0)
		end
		local dir = CFrame.Angles(0, self.manualYaw, 0):VectorToWorldSpace(tgt - eye)
		targetPos = eye
		targetFocus = eye + dir.Unit * 6 + V(0, self.manualPitch * 3, 0)
		fov = C.FirstPersonFov
		self.pos = self.pos and damp(self.pos, targetPos, 30, dt) or targetPos
		self.focus = self.focus and damp(self.focus, targetFocus, 18, dt) or targetFocus
	else
		local manual = CFrame.Angles(0, self.manualYaw, 0)
		if cine then
			-- кинематографичный облёт сбоку
			local a = math.clamp((now - cine.t0) / math.max(cine.untilT - cine.t0, 0.1), 0, 1)
			local side = perp * cine.side
			local around = CFrame.Angles(0, (a - 0.5) * 0.9 * cine.side + self.manualYaw, 0):VectorToWorldSpace(side)
			targetFocus = mid + V(0, -0.4, 0)
			targetPos = mid + around * C.CinematicDistance * 0.8 + V(0, 3.4 - a * 0.9, 0)
			fov = C.BaseFov - 4
		elseif state == "Mat" or state == "Exposure" then
			-- партер: приподнятая камера сбоку от нижнего (видно, кто сверху и куда его ломают)
			local d = vs and vs.d
			local dRoot = d and self.visuals:VisualRoot(d)
			local dPel = d and self.visuals:PartCF(d, "Pelvis")
			local base = dRoot or pelvis
			local center = dPel and dPel.Position:Lerp(mid, 0.4) or mid
			-- судья в партере стоит слева-спереди от нижнего, камера — справа-спереди
			local side = base.RightVector
			local fwd = flat(base.LookVector)
			if fwd.Magnitude < 0.1 then
				fwd = line
			end
			fwd = fwd.Unit
			local dir = manual:VectorToWorldSpace((side * 0.85 + fwd * 0.55).Unit)
			local dist = C.MatDistance * (self.mode == "First" and 0.8 or 1)
			targetFocus = center + V(0, 0.2, 0)
			targetPos = center + dir * dist + V(0, C.MatHeight + self.manualPitch * 4, 0)
			fov = C.BaseFov
		elseif positional then
			-- нога / захват головы: сбоку на 3/4 от тебя, оба в кадре целиком
			local back = -line
			local dir = manual:VectorToWorldSpace((perp * self.posSide * 0.9 + back * 0.45).Unit)
			local dist = C.BattleDistance * (self.mode == "First" and 0.8 or 1)
			targetFocus = mid + V(0, 0.1, 0)
			targetPos = mid + dir * dist + V(0, 3.6 + self.manualPitch * 4, 0)
			fov = C.BaseFov
		else
			-- 3-е лицо: за спиной, через плечо, оба борца в кадре
			local back = flat(me - them)
			if back.Magnitude < 0.2 then
				back = -flat(pelvis.LookVector)
			end
			back = back.Unit
			back = manual:VectorToWorldSpace(back)
			local right = back:Cross(Vector3.yAxis) * -1
			local trackName = self.visuals:TrackName(char)
			local low = (trackName and Moves.Shots[trackName]) and 1 or 0
			local dist = C.ThirdDistance - low * 1.5
			local sep = flat(them - me).Magnitude
			dist = dist + math.clamp(sep - 4.5, 0, 10) * 0.3
			targetFocus = me:Lerp(them, C.FocusTowardOpponent) + V(0, 0.6 - low * 0.7, 0)
			targetPos = me + back * dist + V(0, C.ThirdHeight - low * 1.3 + self.manualPitch * 4, 0) + right * C.ShoulderOffset
			fov = C.BaseFov
		end
		-- не залезать в стены/трибуны
		local filter = { self.visuals.folder }
		for _, m in ipairs(CollectionService:GetTagged("Wrestler")) do
			table.insert(filter, m)
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then
				table.insert(filter, p.Character)
			end
		end
		self.rayParams.FilterDescendantsInstances = filter
		local from = targetFocus
		local hit = workspace:Raycast(from, targetPos - from, self.rayParams)
		if hit then
			targetPos = hit.Position + (from - targetPos).Unit * 0.6
		end
		self.pos = self.pos and damp(self.pos, targetPos, C.Stiffness, dt) or targetPos
		self.focus = self.focus and damp(self.focus, targetFocus, C.LookStiffness, dt) or targetFocus
	end

	self.fov = dampN(self.fov, fov + self.fovKick, 10, dt)
	cam.FieldOfView = self.fov
	local cf = CFrame.lookAt(self.pos, self.focus)
	if self.shake > 0.01 then
		local s = self.shake
		local t = os.clock() * 40
		cf = cf * CFrame.new(math.noise(t, 0.3) * s * 0.4, math.noise(0.7, t) * s * 0.4, 0)
			* CFrame.Angles(math.noise(t, 2.1) * s * 0.03, math.noise(3.3, t) * s * 0.03, math.noise(t, t) * s * 0.04)
	end
	-- тяжёлое дыхание уставшего: камера медленно «покачивается»
	local stamina = char:GetAttribute("Stamina") or 100
	local tiredK = math.clamp(1 - stamina / Config.Stamina.Tired, 0, 1)
	if char:GetAttribute("Exhausted") then
		tiredK = 1
	end
	if tiredK > 0 then
		local tt = os.clock() * (2.2 + 2.5 * tiredK)
		cf = cf * CFrame.new(0, math.sin(tt) * 0.06 * tiredK, 0) * CFrame.Angles(math.sin(tt) * 0.006 * tiredK, 0, 0)
	end
	cam.CFrame = cf
	cam.Focus = CFrame.new(self.focus)

	-- судья не должен закрывать схватку: если он между камерой и борцами — делаем его прозрачным
	local ref = self.visuals.referee
	local id = char:GetAttribute("MatchId")
	local rp = ref and ref:Position(id)
	if rp then
		local a0 = cf.Position
		local seg = self.focus - a0
		local len = seg.Magnitude
		local fade = 0
		if len > 0.1 then
			local tt = math.clamp((rp + V(0, 2.5, 0) - a0):Dot(seg) / (len * len), 0, 1)
			local closest = a0 + seg * tt
			local off = (rp + V(0, 2.5, 0) - closest).Magnitude
			if tt < 0.95 and off < 2.4 then
				fade = 0.75
			elseif (rp - a0).Magnitude < 4 then
				fade = 0.6
			end
		end
		ref:SetFade(id, fade)
	end
end

return CameraRig
