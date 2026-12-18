--!nonstrict
-- Профили игроков: рейтинг, победы/поражения, туше, тейкдауны и т.д.
-- Хранятся в DataStore (ключ u_<UserId>). Пишем через UpdateAsync (так советует Roblox для
-- ключей, которые может трогать несколько серверов) с простым «замком сессии»: пока сервер
-- держит профиль, в нём записано, какой сервер и когда. Чужой свежий замок — ждём и пробуем
-- ещё раз; замок старше 10 минут считаем брошенным (сервер упал).
--
-- В Studio без «Enable Studio Access to API Services» DataStore недоступен — тогда профили
-- живут только в памяти (в меню будет пометка «статистика не сохраняется»).
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ranks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ranks"))

local Profiles = {}
Profiles.offline = false
Profiles.byPlayer = {}

local STORE_NAME = "FolkstyleProfiles_v1"
local LOCK_STALE = 600
local SAVE_EVERY = 120

local store = nil
do
	local ok, s = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and s then
		store = s
	else
		Profiles.offline = true
	end
end

local function jobId()
	local id = game.JobId
	if not id or id == "" then
		id = "studio"
	end
	return id
end

function Profiles.Default()
	return {
		v = 1,
		rating = Ranks.Start,
		peak = Ranks.Start,
		wins = 0,
		losses = 0,
		ranked = 0, -- сыграно рейтинговых
		pins = 0, -- победы туше
		techs = 0, -- тех. фоллы
		majors = 0,
		takedowns = 0,
		escapes = 0,
		reversals = 0,
		nearfalls = 0,
		botWins = 0,
		streak = 0,
		bestStreak = 0,
		xp = 0,
		tutDone = false,
		history = {}, -- последние 10 матчей
	}
end

local function fill(p)
	local d = Profiles.Default()
	for k, v in pairs(d) do
		if p[k] == nil then
			p[k] = v
		end
	end
	return p
end

-- Загрузка (yield). Возвращает профиль (всегда что-то вернёт).
function Profiles.Load(player)
	local key = "u_" .. tostring(player.UserId)
	local data = nil
	if store and not Profiles.offline then
		for attempt = 1, 4 do
			local locked = false
			local ok, err = pcall(function()
				store:UpdateAsync(key, function(old)
					old = old or Profiles.Default()
					local lock = old._lock
					-- на последней попытке забираем замок себе (старый сервер, скорее всего, уже ушёл)
					if attempt < 4 and lock and lock.job ~= jobId() and (os.time() - (lock.t or 0)) < LOCK_STALE then
						locked = true
						return nil -- не трогаем: профиль открыт на другом сервере
					end
					old._lock = { job = jobId(), t = os.time() }
					data = old
					return old
				end)
			end)
			if ok and not locked then
				break
			end
			if not ok then
				warn("[Profiles] load failed:", err)
				if RunService:IsStudio() then
					Profiles.offline = true
					break
				end
			end
			data = nil
			task.wait(attempt * 2)
		end
	end
	local p = fill(data or Profiles.Default())
	p._lock = nil
	Profiles.byPlayer[player] = p
	return p
end

function Profiles.Get(player)
	return Profiles.byPlayer[player]
end

-- Сохранить (yield). release = снять замок (игрок уходит)
function Profiles.Save(player, release)
	local p = Profiles.byPlayer[player]
	if not p or not store or Profiles.offline then
		return
	end
	local key = "u_" .. tostring(player.UserId)
	local ok, err = pcall(function()
		store:UpdateAsync(key, function(old)
			if old and old._lock and old._lock.job ~= jobId() and (os.time() - (old._lock.t or 0)) < LOCK_STALE then
				return nil -- кто-то другой держит — не затираем
			end
			local out = {}
			for k, v in pairs(p) do
				out[k] = v
			end
			out._lock = (not release) and { job = jobId(), t = os.time() } or nil
			return out
		end)
	end)
	if not ok then
		warn("[Profiles] save failed:", err)
	end
end

function Profiles.Release(player)
	Profiles.Save(player, true)
	Profiles.byPlayer[player] = nil
end

-- Записать итог матча. opts: { win, how, ranked, bot, delta, oppName, score, stats }
function Profiles.Record(player, opts)
	local p = Profiles.byPlayer[player]
	if not p then
		return
	end
	local st = opts.stats or {}
	p.takedowns = p.takedowns + (st.TD or 0)
	p.escapes = p.escapes + (st.E or 0)
	p.reversals = p.reversals + (st.R or 0)
	p.nearfalls = p.nearfalls + (st.NF or 0)
	if opts.bot then
		if opts.win then
			p.botWins = p.botWins + 1
		end
		p.xp = p.xp + (opts.win and 15 or 5)
	elseif opts.friendly then
		-- дружеский матч: без рейтинга и без побед в таблицах (чтобы не накручивали с другом)
		p.xp = p.xp + (opts.win and 20 or 10)
	else
		if opts.win then
			p.wins = p.wins + 1
			p.streak = p.streak + 1
			p.bestStreak = math.max(p.bestStreak, p.streak)
			if opts.how == "FALL" then
				p.pins = p.pins + 1
			elseif opts.how == "TECH FALL" then
				p.techs = p.techs + 1
			elseif opts.how == "MAJOR" then
				p.majors = p.majors + 1
			end
		else
			p.losses = p.losses + 1
			p.streak = 0
		end
		p.xp = p.xp + (opts.win and 40 or 15)
		if opts.ranked then
			p.ranked = p.ranked + 1
			p.rating = math.max(100, p.rating + (opts.delta or 0))
			p.peak = math.max(p.peak, p.rating)
		end
	end
	table.insert(p.history, 1, {
		opp = opts.oppName or "?",
		win = opts.win and true or false,
		how = opts.how or "",
		score = opts.score or "",
		delta = opts.delta or 0,
		ranked = opts.ranked and true or false,
		t = os.time(),
	})
	while #p.history > 10 do
		table.remove(p.history)
	end
end

-- Периодическое сохранение и сохранение при выключении сервера
function Profiles.StartAutosave()
	task.spawn(function()
		while true do
			task.wait(SAVE_EVERY)
			for player in pairs(Profiles.byPlayer) do
				if player.Parent then
					Profiles.Save(player, false)
				end
			end
		end
	end)
	game:BindToClose(function()
		for player in pairs(Profiles.byPlayer) do
			Profiles.Save(player, true)
		end
	end)
end

local _ = Players
return Profiles
