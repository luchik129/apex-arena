--!nonstrict
-- Мультиплеер: лобби, очередь 1 на 1 с рейтингом, тренировка с ботом, обучение, вызов игрока,
-- итоги матча с изменением рейтинга, реванш, просмотр чужих матчей, доски рекордов.
--
-- Поток игрока: лобби -> (площадка или меню) -> матч на свободном ковре нужной локации ->
-- экран итогов (реванш / в лобби) -> лобби.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Locations = require(Shared:WaitForChild("Locations"))

local Arena = require(script.Parent.Arena)
local CharacterFactory = require(script.Parent.CharacterFactory)
local Match = require(script.Parent.Match)
local Profiles = require(script.Parent.Profiles)
local Leaderboards = require(script.Parent.Leaderboards)

local Game = {}
Game.matches = {} -- { m = Match, loc = "gym" }
Game.ps = {} -- player -> { state = "lobby"|"queue"|"match"|"spectate"|"loading", m, w, queueT, ... }
Game.queue = {} -- игроки в рейтинговой очереди (по порядку входа)
Game.challenges = {} -- target -> { from = player, t = os.clock() }

local RESULT_TIME = 12 -- сколько висит экран итогов (реванш)
local INTRO = { ranked = 3.5, friendly = 3.0, bot = 2.2 }
local LONG_WAIT = 25 -- после стольких секунд в очереди предложим бота

local LobbyRemote, InputRemote
local lobby -- результат Arena.BuildLobby
local locs = {} -- id -> результат Arena.BuildLocation

local function now()
	return workspace:GetServerTimeNow()
end

local function send(player, payload)
	if player and player.Parent then
		LobbyRemote:FireClient(player, payload)
	end
end

local function toast(player, text)
	send(player, { type = "Toast", text = text })
end

------------------------------------------------------------------------------------------
-- Профиль -> атрибуты игрока, leaderstats, табличка над головой
------------------------------------------------------------------------------------------
function Game.SyncProfile(player)
	local p = Profiles.Get(player)
	if not p then
		return
	end
	local tier = Ranks.Tier(p.rating)
	player:SetAttribute("Rating", math.floor(p.rating + 0.5))
	player:SetAttribute("Tier", tier.name)
	player:SetAttribute("Wins", p.wins)
	player:SetAttribute("Losses", p.losses)
	player:SetAttribute("Pins", p.pins)
	player:SetAttribute("Techs", p.techs)
	player:SetAttribute("Streak", p.streak)
	player:SetAttribute("BestStreak", p.bestStreak)
	player:SetAttribute("Ranked", p.ranked)
	player:SetAttribute("Takedowns", p.takedowns)
	player:SetAttribute("BotWins", p.botWins)
	player:SetAttribute("XP", p.xp)
	player:SetAttribute("Peak", math.floor(p.peak + 0.5))
	player:SetAttribute("TutDone", p.tutDone)
	player:SetAttribute("StatsOffline", Profiles.offline)
	-- leaderstats: таблица игроков Roblox (Tab на ПК)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		ls = Instance.new("Folder")
		ls.Name = "leaderstats"
		ls.Parent = player
		for _, n in ipairs({ "Rating", "W", "Pins" }) do
			local v = Instance.new("IntValue")
			v.Name = n
			v.Parent = ls
		end
	end
	ls.Rating.Value = math.floor(p.rating + 0.5)
	ls.W.Value = p.wins
	ls.Pins.Value = p.pins
	Game.UpdateNameTag(player)
end

function Game.UpdateNameTag(player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then
		return
	end
	local bb = head:FindFirstChild("NameTag")
	if not bb then
		bb = Instance.new("BillboardGui")
		bb.Name = "NameTag"
		bb.Size = UDim2.fromOffset(180, 44)
		bb.StudsOffset = Vector3.new(0, 2.6, 0)
		bb.MaxDistance = 60
		bb.AlwaysOnTop = false
		bb.Parent = head
		local n = Instance.new("TextLabel")
		n.Name = "N"
		n.BackgroundTransparency = 1
		n.Size = UDim2.new(1, 0, 0.55, 0)
		n.Font = Enum.Font.GothamBlack
		n.TextScaled = true
		n.TextColor3 = Color3.new(1, 1, 1)
		n.TextStrokeTransparency = 0.5
		n.Parent = bb
		local r = Instance.new("TextLabel")
		r.Name = "R"
		r.BackgroundTransparency = 1
		r.Position = UDim2.new(0, 0, 0.58, 0)
		r.Size = UDim2.new(1, 0, 0.42, 0)
		r.Font = Enum.Font.GothamBold
		r.TextScaled = true
		r.TextStrokeTransparency = 0.6
		r.Parent = bb
	end
	local p = Profiles.Get(player)
	local rating = p and p.rating or Ranks.Start
	local tier = Ranks.Tier(rating)
	bb.N.Text = player.DisplayName
	bb.R.Text = Ranks.Label(rating)
	bb.R.TextColor3 = tier.color
	local s = Game.ps[player]
	bb.Enabled = not (s and s.state == "match")
end

------------------------------------------------------------------------------------------
-- Ковры
------------------------------------------------------------------------------------------
local HUMAN_ORDER = { gym = { "gym", "district", "state", "practice" }, district = { "district", "gym", "state", "practice" },
	state = { "state", "district", "gym", "practice" } }
local BOT_ORDER = { "practice", "gym", "district" }

function Game.FreeMat(order)
	for _, locId in ipairs(order) do
		for _, e in ipairs(Game.matches) do
			if e.loc == locId and not e.reserved and not e.m.slots.A and not e.m.slots.B then
				return e
			end
		end
	end
	return nil
end

local function setState(player, state, extra)
	local s = Game.ps[player]
	if not s then
		return
	end
	s.state = state
	for k, v in pairs(extra or {}) do
		s[k] = v
	end
	player:SetAttribute("Mode", state)
	Game.UpdateNameTag(player)
	send(player, { type = "State", state = state })
end

function Game.ToLobby(player)
	local s = Game.ps[player]
	if not s then
		return
	end
	Game.LeaveQueue(player, true)
	s.m, s.w, s.entry = nil, nil, nil
	setState(player, "lobby")
	local char = player.Character
	if char and char:FindFirstChild("HumanoidRootPart") then
		local root = char.HumanoidRootPart
		root.Anchored = false
		local jitter = Vector3.new(math.random(-6, 6), 0, math.random(-4, 4))
		char:PivotTo(lobby.spawn + jitter)
	end
end

-- Убрать игрока из его матча (в лобби не переносит)
local function detach(player)
	local s = Game.ps[player]
	if not s or not s.entry then
		return
	end
	local e, w = s.entry, s.w
	local m = e.m
	if w then
		m:RemoveWrestler(w)
	end
	s.m, s.w, s.entry = nil, nil, nil
	-- никого живого не осталось — ковёр свободен
	if m:HumanCount() == 0 then
		m:Clear()
		e.reserved = false
	elseif m:BotWrestler() == nil and m.mode == "bot" then
		m:Clear()
		e.reserved = false
	end
end

------------------------------------------------------------------------------------------
-- Старт матча
------------------------------------------------------------------------------------------
function Game.StartMatch(players, mode, order, opts)
	opts = opts or {}
	local e = Game.FreeMat(order)
	if not e then
		for _, p in ipairs(players) do
			toast(p, "All mats are busy — try again in a moment")
		end
		return false
	end
	e.reserved = true
	local m = e.m
	m.mode = mode
	m.loc = e.loc
	m.intro = INTRO[mode] or 0
	m.onEnd = Game.OnMatchEnd
	m.onTutStop = Game.OnTutStop
	m.folder:SetAttribute("Mode", mode)
	m.folder:SetAttribute("Loc", e.loc)
	if mode == "bot" or mode == "tutorial" then
		m.botLevel = opts.level or 1
	end
	for _, p in ipairs(players) do
		Game.LeaveQueue(p, true)
		local s = Game.ps[p]
		local char = p.Character
		if not s or not char or not char:FindFirstChild("HumanoidRootPart") then
			e.reserved = false
			m:Clear()
			return false
		end
		-- в локацию: сначала переносим к ковру, потом матч сам расставит по стартовым линиям
		char:PivotTo(m.center + Vector3.new(0, 3, 0))
		local w = m:AddWrestler(char, p, false)
		s.entry, s.m, s.w = e, m, w
		setState(p, "match")
	end
	if mode == "bot" or mode == "tutorial" then
		m:SpawnBot()
		if mode == "tutorial" then
			local s = Game.ps[players[1]]
			m:TutStart(s.w)
		end
	end
	return true
end

function Game.StartBot(player, level)
	local s = Game.ps[player]
	if not s or (s.state ~= "lobby" and s.state ~= "queue" and s.state ~= "spectate") then
		return
	end
	level = math.clamp(tonumber(level) or 1, 1, 3)
	Game.StartMatch({ player }, "bot", BOT_ORDER, { level = level })
end

function Game.StartTutorial(player)
	local s = Game.ps[player]
	if not s or (s.state ~= "lobby" and s.state ~= "queue" and s.state ~= "spectate") then
		return
	end
	Game.StartMatch({ player }, "tutorial", BOT_ORDER, { level = 1 })
end

-- Обучение закончилось (или пропущено): отметить и вернуть в лобби
function Game.OnTutStop(m, finished)
	for _, w in pairs(m.slots) do
		if w and w.player then
			local p = w.player
			local prof = Profiles.Get(p)
			if prof then
				prof.tutDone = true
			end
			Game.SyncProfile(p)
			task.delay(finished and 1.0 or 0, function()
				local s = Game.ps[p]
				if s and s.m == m then
					detach(p)
					Game.ToLobby(p)
					toast(p, finished and "Tutorial complete! Step on RANKED or PRACTICE" or "Tutorial skipped")
					send(p, { type = "OpenMenu" })
				end
			end)
		end
	end
end

------------------------------------------------------------------------------------------
-- Очередь
------------------------------------------------------------------------------------------
function Game.JoinQueue(player)
	local s = Game.ps[player]
	if not s or s.state ~= "lobby" and s.state ~= "spectate" then
		return
	end
	if table.find(Game.queue, player) then
		return
	end
	table.insert(Game.queue, player)
	s.queueT = os.clock()
	s.longSent = false
	setState(player, "queue")
	send(player, { type = "Queue", on = true, t0 = now() })
end

function Game.LeaveQueue(player, silent)
	local i = table.find(Game.queue, player)
	if i then
		table.remove(Game.queue, i)
		local s = Game.ps[player]
		if s and s.state == "queue" and not silent then
			setState(player, "lobby")
		end
		send(player, { type = "Queue", on = false })
	end
end

-- Подбор пары: сначала самые близкие по рейтингу; допуск растёт со временем ожидания
function Game.Matchmake()
	local q = Game.queue
	if #q >= 2 then
		local best, bi, bj = math.huge, nil, nil
		for i = 1, #q do
			for j = i + 1, #q do
				local a, b = q[i], q[j]
				local pa, pb = Profiles.Get(a), Profiles.Get(b)
				local ra, rb = pa and pa.rating or Ranks.Start, pb and pb.rating or Ranks.Start
				local waited = math.max(os.clock() - (Game.ps[a].queueT or 0), os.clock() - (Game.ps[b].queueT or 0))
				local allow = 150 + 25 * waited
				local diff = math.abs(ra - rb)
				if diff <= allow and diff < best then
					best, bi, bj = diff, i, j
				end
			end
		end
		if bi then
			local a, b = q[bi], q[bj]
			local pa, pb = Profiles.Get(a), Profiles.Get(b)
			local avg = ((pa and pa.rating or Ranks.Start) + (pb and pb.rating or Ranks.Start)) / 2
			local venue = Ranks.Venue(avg)
			Game.StartMatch({ a, b }, "ranked", HUMAN_ORDER[venue])
		end
	end
	-- долго ждёшь — предложим бота (очередь при этом не теряется, пока не нажмёшь)
	for _, p in ipairs(Game.queue) do
		local s = Game.ps[p]
		if s and not s.longSent and os.clock() - (s.queueT or 0) > LONG_WAIT then
			s.longSent = true
			send(p, { type = "Queue", on = true, long = true, t0 = now() - (os.clock() - s.queueT) })
		end
	end
end

------------------------------------------------------------------------------------------
-- Вызов игрока (дружеский матч, без рейтинга)
------------------------------------------------------------------------------------------
function Game.Challenge(from, target)
	if not target or target == from then
		return
	end
	local sf, st = Game.ps[from], Game.ps[target]
	if not sf or not st or (sf.state ~= "lobby" and sf.state ~= "queue") then
		return
	end
	if st.state ~= "lobby" and st.state ~= "queue" then
		return toast(from, target.DisplayName .. " is busy")
	end
	Game.challenges[target] = { from = from, t = os.clock() }
	send(target, { type = "Challenge", from = from.UserId, name = from.DisplayName,
		rating = math.floor((Profiles.Get(from) or { rating = Ranks.Start }).rating + 0.5) })
	toast(from, "Challenge sent to " .. target.DisplayName)
end

function Game.Answer(target, fromId, accept)
	local c = Game.challenges[target]
	Game.challenges[target] = nil
	if not c or not c.from or c.from.UserId ~= fromId or os.clock() - c.t > 20 then
		return
	end
	if not accept then
		return toast(c.from, target.DisplayName .. " declined")
	end
	local sf, st = Game.ps[c.from], Game.ps[target]
	if not sf or not st or (sf.state ~= "lobby" and sf.state ~= "queue") or (st.state ~= "lobby" and st.state ~= "queue") then
		return
	end
	Game.StartMatch({ c.from, target }, "friendly", HUMAN_ORDER.gym)
end

------------------------------------------------------------------------------------------
-- Итоги матча
------------------------------------------------------------------------------------------
function Game.OnMatchEnd(m, winner, how)
	local A, B = m.slots.A, m.slots.B
	local humans = {}
	for _, w in ipairs({ A, B }) do
		if w and w.player and Game.ps[w.player] then
			table.insert(humans, w)
		end
	end
	local mode = m.mode or "bot"
	local ranked = (mode == "ranked") and #humans == 2
	local deltas = {}
	if ranked then
		local loser = m:Other(winner)
		local pw, pl = Profiles.Get(winner.player), Profiles.Get(loser.player)
		if pw and pl then
			local up, down = Ranks.Delta(pw.rating, pl.rating, pw.ranked, pl.ranked, how)
			deltas[winner] = up
			deltas[loser] = down
		end
	end
	for _, w in ipairs(humans) do
		local p = w.player
		local prof = Profiles.Get(p)
		local opp = m:Other(w)
		local oldRating = prof and prof.rating or Ranks.Start
		local oldTier = Ranks.Tier(oldRating)
		local win = (w == winner)
		local myScore = m.score[w.corner] or 0
		local hisScore = opp and m.score[opp.corner] or 0
		if prof and mode ~= "tutorial" then
			Profiles.Record(p, {
				win = win,
				how = how,
				ranked = ranked,
				bot = (mode == "bot"),
				friendly = (mode == "friendly"),
				delta = deltas[w] or 0,
				oppName = opp and opp.name or "?",
				score = string.format("%d-%d", myScore, hisScore),
				stats = w.stats,
			})
			if mode ~= "bot" then
				Leaderboards.Submit(p, prof)
			end
		end
		Game.SyncProfile(p)
		local newRating = prof and prof.rating or Ranks.Start
		local newTier = Ranks.Tier(newRating)
		send(p, {
			type = "Result",
			win = win,
			how = how,
			mode = mode,
			ranked = ranked,
			delta = deltas[w] or 0,
			rating = math.floor(newRating + 0.5),
			oldRating = math.floor(oldRating + 0.5),
			tier = newTier.name,
			promoted = (newTier.name ~= oldTier.name) and (newRating > oldRating),
			demoted = (newTier.name ~= oldTier.name) and (newRating < oldRating),
			score = { me = myScore, him = hisScore },
			opp = opp and opp.name or "?",
			stats = w.stats,
			streak = prof and prof.streak or 0,
			time = RESULT_TIME,
			canRematch = true,
		})
	end
	Game.RefreshServerBoard()
	-- окно реванша
	-- (не epoch: он меняется, когда кто-то уходит с ковра во время итогов)
	local token = { want = {}, t = os.clock() }
	m.rematch = token
	task.delay(RESULT_TIME, function()
		if m.rematch ~= token then
			return
		end
		m.rematch = nil
		Game.EndSession(m)
	end)
end

-- После итогов: все, кто ещё на ковре, — в лобби
function Game.EndSession(m)
	local list = {}
	for _, w in pairs(m.slots) do
		if w and w.player then
			table.insert(list, w.player)
		end
	end
	for _, p in ipairs(list) do
		detach(p)
		Game.ToLobby(p)
	end
	m:Clear()
	for _, e in ipairs(Game.matches) do
		if e.m == m then
			e.reserved = false
		end
	end
end

function Game.Rematch(player)
	local s = Game.ps[player]
	local m = s and s.m
	if not m or not m.rematch then
		return
	end
	m.rematch.want[player] = true
	local humans, ready = 0, 0
	for _, w in pairs(m.slots) do
		if w and w.player then
			humans = humans + 1
			if m.rematch.want[w.player] then
				ready = ready + 1
			else
				send(w.player, { type = "RematchAsk", name = player.DisplayName })
			end
		end
	end
	if humans > 0 and ready == humans and (m:HumanCount() == 2 or m:BotWrestler()) then
		m.rematch = nil
		for _, w in pairs(m.slots) do
			if w and w.player then
				send(w.player, { type = "Rematch" })
			end
		end
		m:NewMatch()
	end
end

-- Выйти из матча посреди схватки (с человеком = поражение)
function Game.Leave(player)
	local s = Game.ps[player]
	if not s then
		return
	end
	if s.state == "spectate" then
		return Game.ToLobby(player)
	end
	local m = s.m
	if not m then
		return Game.ToLobby(player)
	end
	if m.state ~= "Over" and m:HumanCount() == 2 and s.w then
		m:Forfeit(s.w) -- запишет поражение (OnMatchEnd)
	end
	if m.rematch then
		m.rematch.want[player] = nil
	end
	detach(player)
	Game.ToLobby(player)
	Game.NotifyOppLeft(m, player)
end

-- Соперник ушёл с экрана итогов: реванша не будет
function Game.NotifyOppLeft(m, who)
	if not m.rematch then
		return
	end
	for _, w in pairs(m.slots) do
		if w and w.player and w.player ~= who then
			send(w.player, { type = "OppLeft", name = who.DisplayName })
		end
	end
end

------------------------------------------------------------------------------------------
-- Зрители
------------------------------------------------------------------------------------------
function Game.Watch(player, matId)
	local s = Game.ps[player]
	if not s or (s.state ~= "lobby" and s.state ~= "spectate") then
		return
	end
	for _, e in ipairs(Game.matches) do
		if e.m.id == matId and e.m.slots.A and e.m.slots.B then
			local char = player.Character
			local spec = locs[e.loc] and locs[e.loc].spectator
			if char and spec then
				char:PivotTo(spec + Vector3.new(math.random(-8, 8), 0, 0))
				setState(player, "spectate", { watching = matId })
			end
			return
		end
	end
end

------------------------------------------------------------------------------------------
-- Доски в лобби
------------------------------------------------------------------------------------------
local function fillBoard(sg, rows)
	if not sg then
		return
	end
	local list = sg:FindFirstChild("List")
	for i = 1, 10 do
		local row = list and list:FindFirstChild("Row" .. i)
		if row then
			row.Text = rows[i] or ""
		end
	end
end

function Game.RefreshGlobalBoards(boards)
	for _, k in ipairs({ "rating", "wins", "pins" }) do
		local rows = {}
		for i, e in ipairs(boards[k] or {}) do
			rows[i] = string.format("%d.  %s   %s", i, e.name, tostring(math.floor(e.value + 0.5)))
		end
		if #rows == 0 then
			rows[1] = "No results yet — be the first!"
		end
		fillBoard(lobby.boards[k], rows)
	end
end

function Game.RefreshServerBoard()
	local entries, rows = {}, {}
	for _, p in ipairs(Players:GetPlayers()) do
		local prof = Profiles.Get(p)
		if prof then
			table.insert(entries, { id = p.UserId, name = p.DisplayName, rating = math.floor(prof.rating + 0.5),
				wins = prof.wins, losses = prof.losses, pins = prof.pins, tier = Ranks.Tier(prof.rating).name })
		end
	end
	Leaderboards.PublishServer(entries)
	for i, e in ipairs(entries) do
		rows[i] = string.format("%d.  %s   %s %d  ·  %d-%d", i, e.name, e.tier, e.rating, e.wins, e.losses)
	end
	fillBoard(lobby.boards.server, rows)
end

function Game.RefreshLive()
	local rows, live = {}, {}
	for _, e in ipairs(Game.matches) do
		local m = e.m
		local A, B = m.slots.A, m.slots.B
		if A and B and m.mode ~= "tutorial" then
			local loc = Locations.ById[e.loc]
			table.insert(rows, string.format("%s  %s %d - %d %s", loc and loc.title or e.loc, A.name, m.score.A, m.score.B, B.name))
			table.insert(live, { id = m.id, loc = loc and loc.title or e.loc, a = A.name, b = B.name,
				sa = m.score.A, sb = m.score.B, mode = m.mode or "" })
		end
	end
	if #rows == 0 then
		rows[1] = "No matches right now"
	end
	fillBoard(lobby.boards.live, rows)
	ReplicatedStorage:SetAttribute("LiveMatches", game:GetService("HttpService"):JSONEncode(live))
end

------------------------------------------------------------------------------------------
-- Игроки
------------------------------------------------------------------------------------------
local function setupCharacter(player, char)
	char:WaitForChild("HumanoidRootPart")
	char:SetAttribute("Skin", (player.UserId % 4) + 1)
	CollectionService:AddTag(char, "Body")
	-- «вызвать на схватку»: подсказка на персонаже (свою кнопку клиент прячет сам)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ChallengePrompt"
	prompt.ActionText = "Challenge"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.Parent = char.HumanoidRootPart
	prompt.Triggered:Connect(function(by)
		Game.Challenge(by, player)
	end)
	Game.UpdateNameTag(player)
	local s = Game.ps[player]
	if s and s.state ~= "match" then
		char:PivotTo(lobby.spawn + Vector3.new(math.random(-6, 6), 0, math.random(-4, 4)))
	end
end

function Game.OnPlayerAdded(player)
	Game.ps[player] = { state = "loading" }
	player.CharacterAdded:Connect(function(char)
		setupCharacter(player, char)
	end)
	local prof = Profiles.Load(player)
	if not player.Parent then
		return
	end
	if prof.tutDone then
		player:SetAttribute("TutDone", true)
	end
	-- обучение помечает игрока атрибутом TutDone
	player:GetAttributeChangedSignal("TutDone"):Connect(function()
		local p = Profiles.Get(player)
		if p and player:GetAttribute("TutDone") then
			p.tutDone = true
		end
	end)
	Game.SyncProfile(player)
	setState(player, "lobby")
	player:LoadCharacter()
	Game.RefreshServerBoard()
	-- новичок: сразу обучение (можно пропустить)
	if not prof.tutDone then
		task.delay(1.5, function()
			local s = Game.ps[player]
			if s and s.state == "lobby" and player.Character then
				Game.StartTutorial(player)
			end
		end)
	else
		send(player, { type = "OpenMenu" })
	end
end

function Game.OnPlayerRemoving(player)
	local s = Game.ps[player]
	Game.LeaveQueue(player, true)
	Game.challenges[player] = nil
	if s and s.m then
		local m = s.m
		if m.state ~= "Over" and m:HumanCount() == 2 and s.w then
			m:Forfeit(s.w)
		end
		detach(player)
		Game.NotifyOppLeft(m, player)
	end
	Game.ps[player] = nil
	task.spawn(function()
		Profiles.Release(player)
	end)
	Game.RefreshServerBoard()
end

------------------------------------------------------------------------------------------
-- Запросы клиента
------------------------------------------------------------------------------------------
function Game.OnLobby(player, kind, a, b)
	if type(kind) ~= "string" then
		return
	end
	local s = Game.ps[player]
	if not s then
		return
	end
	if kind == "Queue" then
		if a == "ranked" then
			Game.JoinQueue(player)
		elseif a == "bot" then
			Game.StartBot(player, b)
		end
	elseif kind == "Tutorial" then
		Game.StartTutorial(player)
	elseif kind == "Cancel" then
		Game.LeaveQueue(player)
	elseif kind == "Leave" then
		Game.Leave(player)
	elseif kind == "Rematch" then
		Game.Rematch(player)
	elseif kind == "Lobby" then
		if s.state == "match" then
			if s.m and s.m.state ~= "Over" and s.m:HumanCount() == 2 then
				return -- посреди матча с человеком — только через Leave (с подтверждением)
			end
			local m = s.m
			if m and m.rematch then
				m.rematch.want[player] = nil
			end
			detach(player)
			if m then
				Game.NotifyOppLeft(m, player)
			end
		end
		Game.ToLobby(player)
	elseif kind == "Watch" then
		Game.Watch(player, tonumber(a))
	elseif kind == "Challenge" then
		Game.Challenge(player, Players:GetPlayerByUserId(tonumber(a) or 0))
	elseif kind == "Answer" then
		Game.Answer(player, tonumber(a), b == true)
	end
end

------------------------------------------------------------------------------------------
-- Запуск
------------------------------------------------------------------------------------------
function Game.Start()
	Players.CharacterAutoLoads = false
	CharacterFactory.SetupCollisionGroups()
	local template = CharacterFactory.Make("StarterCharacter")
	local old = StarterPlayer:FindFirstChild("StarterCharacter")
	if old then
		old:Destroy()
	end
	template.Parent = StarterPlayer

	InputRemote = Net.Get("Input")
	Net.Get("Event")
	LobbyRemote = Net.Get("Lobby")

	-- мир: лобби + локации с коврами
	Arena.SetupLighting()
	lobby = Arena.BuildLobby(Locations.ById.lobby)
	local id = 0
	for _, def in ipairs(Locations.List) do
		if def.style then
			local r = Arena.BuildLocation(def)
			locs[def.id] = r
			for _, cf in ipairs(r.mats) do
				id = id + 1
				local m = Match.new(id, cf)
				m.loc = def.id
				m.folder:SetAttribute("Loc", def.id)
				table.insert(Game.matches, { m = m, loc = def.id })
			end
		end
	end

	-- площадки в лобби
	local padDebounce = {}
	for kind, touch in pairs(lobby.pads) do
		touch.Touched:Connect(function(hit)
			local char = hit:FindFirstAncestorOfClass("Model")
			local player = char and Players:GetPlayerFromCharacter(char)
			if not player then
				return
			end
			local key = tostring(player.UserId) .. kind
			if padDebounce[key] and os.clock() - padDebounce[key] < 3 then
				return
			end
			padDebounce[key] = os.clock()
			local s = Game.ps[player]
			if not s or s.state ~= "lobby" then
				return
			end
			if kind == "ranked" then
				Game.JoinQueue(player)
			elseif kind == "bot" then
				send(player, { type = "PickBot" })
			elseif kind == "tutorial" then
				Game.StartTutorial(player)
			end
		end)
	end

	Leaderboards.onUpdate = Game.RefreshGlobalBoards
	Leaderboards.Start()
	Profiles.StartAutosave()

	Players.PlayerAdded:Connect(Game.OnPlayerAdded)
	Players.PlayerRemoving:Connect(Game.OnPlayerRemoving)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(Game.OnPlayerAdded, p)
	end

	LobbyRemote.OnServerEvent:Connect(Game.OnLobby)
	-- нажатия в матче
	InputRemote.OnServerEvent:Connect(function(player, kind, a, b)
		if type(kind) ~= "string" then
			return
		end
		local s = Game.ps[player]
		if not s or not s.m or not s.w then
			return
		end
		if kind == "BotLevel" and s.m.mode ~= "bot" then
			return
		end
		s.m:HandleInput(s.w, kind, a, b)
	end)

	-- подбор пар и доски
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(1)
			tick = tick + 1
			local ok, err = pcall(Game.Matchmake)
			if not ok then
				warn("[Game] matchmake error:", err)
			end
			if tick % 3 == 0 then
				pcall(Game.RefreshLive)
			end
			-- просроченные вызовы
			for target, c in pairs(Game.challenges) do
				if os.clock() - c.t > 20 then
					Game.challenges[target] = nil
				end
			end
		end
	end)
end

function Game.Update(dt)
	for _, e in ipairs(Game.matches) do
		e.m:Update(dt)
	end
end

return Game
