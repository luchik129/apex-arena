--!nonstrict
-- Динамичная «спортивная» камера (как в волейболе/баскетболе на Roblox):
--  * 3-е лицо: близко, через плечо, всегда держит в кадре обоих борцов;
--    сама поворачивается за схваткой, на проходе ныряет ниже и «пинает» FOV;
--  * 1-е лицо: из головы борца (видны свои руки в хендфайте), взгляд на соперника;
--  * на тейкдаунах — короткий кинематографичный облёт сбоку + тряска на ударе о ковёр;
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
	local char = self.player.Character
	if char then
		self.visuals:SetFirstPerson(char, self.mode == "First")
	end
	return self.mode
end

function CameraRig:Shake(amount)
	self.shake = math.max(self.shake, amount)
end

function CameraRig:OnEvent(ev)
	local char = self.player.Character
	if not char then
		return
	end
	local now = Net.Now()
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
	elseif ev.type == "Seq" and (ev.a == char or ev.d == char) then
		local scoring = string.sub(ev.name, 1, 3) == "TD_" or ev.name == "GoBehind"
		local dur = Moves.Sequences[ev.name] and Moves.Sequences[ev.name].dur or 1
		self.cine = {
			t0 = ev.t0,
			untilT = ev.t0 + dur + (scoring and Config.Scoring.ResetDelay or 0.1),
			anchor = ev.anchor,
			side = (math.random() < 0.5) and 1 or -1,
		}
		local slamAt = scoring and (ev.name == "GoBehind" and 0.35 or 0.7) or 0.12
		task.delay(math.max(0, ev.t0 + slamAt - now), function()
			self:Shake(scoring and 0.6 or 0.3)
		end)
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
	if cine and now > cine.untilT then
		self.cine = nil
		cine = nil
	end

	if self.mode == "First" and not cine then
		local eye = (headCF * CFrame.new(0, 0.1, -0.35)).Position
		local tgt = oppHead and oppHead.Position:Lerp(them, 0.35) or (eye + headCF.LookVector * 5)
		local dir = (tgt - eye)
		local yawCF = CFrame.Angles(0, self.manualYaw, 0)
		dir = yawCF:VectorToWorldSpace(dir)
		targetPos = eye
		targetFocus = eye + dir.Unit * 6 + V(0, self.manualPitch * 3, 0)
		fov = C.FirstPersonFov
		self.pos = targetPos
		self.focus = self.focus and damp(self.focus, targetFocus, 18, dt) or targetFocus
	else
		if cine then
			-- кинематографичный облёт сбоку
			local a = math.clamp((now - cine.t0) / (cine.untilT - cine.t0), 0, 1)
			local mid = (me + them) / 2
			local side = cine.anchor.RightVector * cine.side
			local around = CFrame.Angles(0, (a - 0.5) * 0.9 * cine.side + self.manualYaw, 0):VectorToWorldSpace(side)
			targetFocus = mid + V(0, -0.4, 0)
			targetPos = mid + around * C.CinematicDistance + V(0, 3.2 - a * 0.8, 0)
			fov = C.BaseFov - 6
		else
			-- 3-е лицо: за спиной, через плечо, оба борца в кадре
			local back = flat(me - them)
			if back.Magnitude < 0.2 then
				back = -flat(pelvis.LookVector)
			end
			back = back.Unit
			back = CFrame.Angles(0, self.manualYaw, 0):VectorToWorldSpace(back)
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
	cam.CFrame = cf
	cam.Focus = CFrame.new(self.focus)
end

return CameraRig
