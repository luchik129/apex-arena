--!nonstrict
-- Точка входа клиента: собираем ввод, визуал, контроллер, камеру и HUD.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local HUD = require(script.Parent:WaitForChild("HUD"))
local Input = require(script.Parent:WaitForChild("Input"))
local Visuals = require(script.Parent:WaitForChild("Visuals"))
local Controller = require(script.Parent:WaitForChild("Controller"))
local CameraRig = require(script.Parent:WaitForChild("CameraRig"))

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local hud = HUD.new()
local input = Input.new(hud)
local visuals = Visuals.new()
local controller = Controller.new(visuals, input)
local cameraRig = CameraRig.new(visuals, input)

local InputRemote = Net.Get("Input")
local EventRemote = Net.Get("Event")

-- Стандартное управление Roblox (стик/прыжок) выключаем, пока ты борец
local controls = nil
task.spawn(function()
	local ok, pm = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
	end)
	if ok and pm then
		controls = pm:GetControls()
	end
end)

local function isWrestler()
	local c = player.Character
	return c ~= nil and c:GetAttribute("Wrestler") == true
end

local lastWrestler = nil
local function refreshMode()
	local w = isWrestler()
	if w == lastWrestler then
		return
	end
	lastWrestler = w
	if controls then
		if w then
			controls:Disable()
		else
			controls:Enable()
		end
	end
end

-- кнопки-слоты: и нажатие, и отпускание (удержание продлевает действие)
input:OnSlot(function(slot, down)
	hud:SetHeld(slot, down)
	controller:Slot(slot, down)
end)
hud:OnSlot(function(slot, down)
	controller:Slot(slot, down)
end)
hud:SetVisuals(visuals, controller)

local function toggleCam()
	local mode = cameraRig:ToggleMode()
	hud.camButton.Text = (mode == "First") and "CAM: 1ST" or "CAM: 3RD"
end
input:OnCameraToggle(toggleCam)
hud.camButton.Activated:Connect(toggleCam)

hud.botButton.Activated:Connect(function()
	local f = hud.folder
	if not f then
		return
	end
	local lvl = (f:GetAttribute("BotLevel") or 2) % 3 + 1
	InputRemote:FireServer("BotLevel", lvl)
end)

EventRemote.OnClientEvent:Connect(function(ev)
	if type(ev) ~= "table" then
		return
	end
	visuals:OnEvent(ev)
	controller:OnEvent(ev)
	cameraRig:OnEvent(ev)
	hud:OnEvent(ev)
end)

local function bindMatch(char)
	local id = char:GetAttribute("MatchId")
	local folder = nil
	if id and char:GetAttribute("Wrestler") == true then
		local matches = ReplicatedStorage:WaitForChild("Matches", 5)
		folder = matches and matches:FindFirstChild("Mat" .. id)
	end
	hud:BindMatch(folder, char:GetAttribute("Corner"))
	refreshMode()
	cameraRig.headHidden = nil
end

local function onCharacter(char)
	controller:SetCharacter(char)
	for _, attr in ipairs({ "MatchId", "Corner", "Wrestler" }) do
		char:GetAttributeChangedSignal(attr):Connect(function()
			bindMatch(char)
		end)
	end
	bindMatch(char)
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

RunService:BindToRenderStep("WrestleControl", Enum.RenderPriority.Input.Value + 1, function(dt)
	refreshMode()
	controller:Update(dt)
	hud:Update(dt)
end)
RunService:BindToRenderStep("WrestleVisuals", Enum.RenderPriority.Camera.Value - 1, function(dt)
	visuals:Update(dt)
end)
RunService:BindToRenderStep("WrestleCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	cameraRig:Update(dt)
end)
