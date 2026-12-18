--!nonstrict
-- Свет под локацию: когда камера переходит в другую локацию, плавно меняем Lighting
-- (изменения на клиенте видны только этому игроку) и показываем название места.
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locations = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locations"))

local LocationFX = {}
LocationFX.__index = LocationFX

function LocationFX.new(onEnter)
	local self = setmetatable({}, LocationFX)
	self.current = nil
	self.onEnter = onEnter
	self.acc = 0
	return self
end

-- цветокоррекция лежит в Lighting (default.project.json); если её удалили — просто не трогаем
local function cc()
	return Lighting:FindFirstChild("GymGrade")
end

function LocationFX:Apply(loc, instant)
	local L = loc.light
	if not L then
		return
	end
	local info = TweenInfo.new(instant and 0 or 0.8, Enum.EasingStyle.Sine)
	Lighting.ClockTime = L.ClockTime
	TweenService:Create(Lighting, info, {
		Brightness = L.Brightness,
		Ambient = L.Ambient,
		OutdoorAmbient = L.OutdoorAmbient,
		ExposureCompensation = L.Exposure,
	}):Play()
	local grade = cc()
	if grade then
		TweenService:Create(grade, info, {
			Saturation = L.Saturation,
			Contrast = L.Contrast,
			TintColor = L.Tint,
		}):Play()
	end
end

function LocationFX:Update(dt)
	self.acc = self.acc + dt
	if self.acc < 0.25 then
		return
	end
	self.acc = 0
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local loc = Locations.At(cam.CFrame.Position)
	if loc and loc ~= self.current then
		local first = self.current == nil
		self.current = loc
		self:Apply(loc, first)
		if self.onEnter then
			self.onEnter(loc, first)
		end
	end
end

return LocationFX
