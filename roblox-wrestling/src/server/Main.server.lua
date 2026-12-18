--!nonstrict
-- Точка входа сервера: строим зал, персонажа-капсулу, ковры и раздаём игроков по коврам.
-- Один игрок на ковре -> против спарринг-бота. Второй игрок занимает место бота.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local Arena = require(script.Parent.Arena)
local CharacterFactory = require(script.Parent.CharacterFactory)
local Match = require(script.Parent.Match)

local MAT_COUNT = 2

Players.CharacterAutoLoads = false
CharacterFactory.SetupCollisionGroups()

-- Персонаж-капсула для всех игроков
local template = CharacterFactory.Make("StarterCharacter")
local old = StarterPlayer:FindFirstChild("StarterCharacter")
if old then
	old:Destroy()
end
template.Parent = StarterPlayer

local InputRemote = Net.Get("Input")
Net.Get("Event")

local matCFs, spectatorSpawn = Arena.Build(MAT_COUNT)
local matches = {}
for i, cf in ipairs(matCFs) do
	matches[i] = Match.new(i, cf)
end

local byPlayer = {} -- player -> {match, w}

local function assign(player)
	-- 1) ковёр, где человек тренируется с ботом -> заменяем бота
	for _, m in ipairs(matches) do
		if m:HumanCount() == 1 and m:BotWrestler() then
			m:RemoveBot()
			return m
		end
	end
	-- 2) пустой ковёр -> человек + бот
	for _, m in ipairs(matches) do
		if m:HumanCount() == 0 then
			return m, true
		end
	end
	return nil
end

local function onCharacter(player, character)
	local info = byPlayer[player]
	if info and info.w then
		info.match:RemoveWrestler(info.w)
		info.w = nil
	end
	local m, withBot = assign(player)
	if not m then
		-- мест нет — зритель на трибуне
		character:PivotTo(spectatorSpawn)
		byPlayer[player] = { match = nil }
		return
	end
	local w = m:AddWrestler(character, player, false)
	byPlayer[player] = { match = m, w = w }
	if withBot then
		m:SpawnBot()
		-- новичок сначала проходит короткое обучение (можно пропустить)
		if not player:GetAttribute("TutDone") then
			m:TutStart(w)
		end
	end
end

local function setupPlayer(player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart")
		onCharacter(player, character)
	end)
	player:LoadCharacter()
end

Players.PlayerAdded:Connect(setupPlayer)

Players.PlayerRemoving:Connect(function(player)
	local info = byPlayer[player]
	byPlayer[player] = nil
	if info and info.match and info.w then
		local m = info.match
		m:RemoveWrestler(info.w)
		if m:HumanCount() == 1 and not m:BotWrestler() then
			m:SpawnBot()
		end
	end
end)

-- Ввод: ("P", слот, время) нажал · ("R", слот, время) отпустил · ("Choose", вариант) · ("BotLevel", n)
-- · ("Tut", "start"/"skip") обучение
InputRemote.OnServerEvent:Connect(function(player, kind, a, b)
	if type(kind) ~= "string" then
		return
	end
	local info = byPlayer[player]
	if not info or not info.match or not info.w then
		return
	end
	info.match:HandleInput(info.w, kind, a, b)
end)

RunService.Heartbeat:Connect(function(dt)
	for _, m in ipairs(matches) do
		m:Update(dt)
	end
end)

for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(setupPlayer, p)
end
