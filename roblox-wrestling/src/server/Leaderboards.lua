--!nonstrict
-- Таблицы рекордов: глобальные (OrderedDataStore — общие для всех серверов игры) и «в этом зале»
-- (игроки на сервере). Запись — пачкой раз в 60 с (бережём лимиты DataStore), чтение топ-10 —
-- раз в 2 минуты. Результат кладём в ReplicatedStorage.Leaderboards (атрибуты с JSON), клиенты
-- рисуют меню, а доски в лобби обновляет сервер.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Leaderboards = {}
Leaderboards.boards = { rating = {}, wins = {}, pins = {} }
Leaderboards.names = {} -- userId -> имя (кэш)

local STORES = { rating = "LB_Rating_v1", wins = "LB_Wins_v1", pins = "LB_Pins_v1" }
local FLUSH_EVERY = 60
local READ_EVERY = 120
local TOP = 10

local stores = {}
local offline = false
for k, name in pairs(STORES) do
	local ok, s = pcall(function()
		return DataStoreService:GetOrderedDataStore(name)
	end)
	if ok and s then
		stores[k] = s
	else
		offline = true
	end
end

local pending = {} -- userId -> { rating, wins, pins, name }
local known = {} -- офлайн-режим: всё, что видели на этом сервере

local folder = ReplicatedStorage:FindFirstChild("Leaderboards")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Leaderboards"
	folder.Parent = ReplicatedStorage
end
Leaderboards.folder = folder

local function nameOf(userId)
	local n = Leaderboards.names[userId]
	if n then
		return n
	end
	local plr = Players:GetPlayerByUserId(userId)
	if plr then
		n = plr.DisplayName
	else
		local ok, res = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		n = ok and res or ("#" .. tostring(userId))
	end
	Leaderboards.names[userId] = n
	return n
end

-- После матча: запомнить новые значения игрока (уйдут в DataStore при следующем сбросе)
function Leaderboards.Submit(player, profile)
	local id = player.UserId
	Leaderboards.names[id] = player.DisplayName
	local entry = {
		rating = math.floor(profile.rating + 0.5),
		wins = profile.wins,
		pins = profile.pins,
	}
	pending[id] = entry
	known[id] = entry
end

local function publish()
	for k, list in pairs(Leaderboards.boards) do
		folder:SetAttribute(k, HttpService:JSONEncode(list))
	end
	folder:SetAttribute("Offline", offline)
	folder:SetAttribute("Updated", os.time())
	if Leaderboards.onUpdate then
		Leaderboards.onUpdate(Leaderboards.boards)
	end
end

-- «В этом зале»: все игроки сервера по рейтингу (обновляется сразу)
function Leaderboards.PublishServer(entries)
	table.sort(entries, function(a, b)
		return a.rating > b.rating
	end)
	folder:SetAttribute("server", HttpService:JSONEncode(entries))
	if Leaderboards.onServer then
		Leaderboards.onServer(entries)
	end
end

local function readOffline()
	for k in pairs(Leaderboards.boards) do
		local list = {}
		for id, e in pairs(known) do
			table.insert(list, { id = id, name = nameOf(id), value = e[k] })
		end
		table.sort(list, function(a, b)
			return a.value > b.value
		end)
		while #list > TOP do
			table.remove(list)
		end
		Leaderboards.boards[k] = list
	end
end

function Leaderboards.Flush()
	if offline then
		return
	end
	local batch = pending
	pending = {}
	for id, e in pairs(batch) do
		for k, s in pairs(stores) do
			local ok, err = pcall(function()
				s:SetAsync("u_" .. tostring(id), e[k])
			end)
			if not ok then
				warn("[Leaderboards] write failed:", err)
				pending[id] = pending[id] or e
			end
		end
	end
end

function Leaderboards.Read()
	if offline then
		readOffline()
		return publish()
	end
	for k, s in pairs(stores) do
		local ok, pages = pcall(function()
			return s:GetSortedAsync(false, TOP)
		end)
		if ok and pages then
			local list = {}
			for _, item in ipairs(pages:GetCurrentPage()) do
				local id = tonumber(string.match(item.key, "%d+"))
				if id then
					table.insert(list, { id = id, name = nameOf(id), value = item.value })
				end
			end
			Leaderboards.boards[k] = list
		else
			warn("[Leaderboards] read failed:", pages)
		end
	end
	publish()
end

function Leaderboards.Start()
	task.spawn(function()
		Leaderboards.Read()
		local lastRead, lastFlush = os.clock(), os.clock()
		while true do
			task.wait(5)
			if os.clock() - lastFlush >= FLUSH_EVERY then
				lastFlush = os.clock()
				Leaderboards.Flush()
			end
			if os.clock() - lastRead >= READ_EVERY or (offline and next(known) ~= nil and os.clock() - lastRead >= 10) then
				lastRead = os.clock()
				Leaderboards.Read()
			end
		end
	end)
	game:BindToClose(function()
		Leaderboards.Flush()
	end)
end

function Leaderboards.IsOffline()
	return offline
end

return Leaderboards
