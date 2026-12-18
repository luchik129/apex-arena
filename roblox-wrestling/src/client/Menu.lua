--!nonstrict
-- Меню и экраны мультиплеера:
--  * лобби: логотип, карточка игрока (ранг, рейтинг, прогресс до следующего ранга, W-L, туше),
--    кнопки RANKED 1v1 / PRACTICE / TUTORIAL / LEADERBOARDS / WATCH LIVE;
--  * баннер поиска соперника (таймер, отмена, «пока никого — бот?»);
--  * выбор сложности бота, таблицы рекордов (глобальные и «в этом зале»), живые матчи;
--  * вызов от другого игрока (принять / отклонить);
--  * представление борцов «VS» перед матчем;
--  * итоги: победа/поражение, как, счёт, рейтинг до/после (+повышение ранга), статистика,
--    РЕВАНШ / В ЛОББИ;
--  * в матче — кнопка выхода (с подтверждением, если соперник человек); у зрителя — «в лобби».
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Ranks = require(Shared:WaitForChild("Ranks"))
local Locations = require(Shared:WaitForChild("Locations"))

local Menu = {}
Menu.__index = Menu

local FONT_T = Enum.Font.GothamBlack
local FONT_B = Enum.Font.GothamBold
local FONT_R = Enum.Font.Gotham
local WHITE = Color3.new(1, 1, 1)
local PANEL = Color3.fromRGB(16, 18, 24)
local PANEL2 = Color3.fromRGB(26, 29, 37)
local MUTED = Color3.fromRGB(160, 164, 176)
local GOLD = Color3.fromRGB(226, 186, 80)
local BLUE = Color3.fromRGB(96, 150, 220)
local GREEN = Color3.fromRGB(110, 200, 130)
local RED = Color3.fromRGB(214, 86, 76)

local HOW = {
	FALL = "BY FALL",
	["TECH FALL"] = "TECHNICAL FALL",
	MAJOR = "MAJOR DECISION",
	DECISION = "DECISION",
	FORFEIT = "BY FORFEIT",
	["SUDDEN VICTORY"] = "SUDDEN VICTORY",
	["DQ (STALLING)"] = "DISQUALIFICATION",
}
local MODE_TITLE = { ranked = "RANKED", friendly = "FRIENDLY", bot = "PRACTICE", tutorial = "TUTORIAL" }

------------------------------------------------------------------------------------------
-- Конструкторы
------------------------------------------------------------------------------------------
local function new(class, parent, props)
	local o = Instance.new(class)
	if class == "Frame" or class == "TextLabel" or class == "TextButton" or class == "ImageLabel" or class == "ScrollingFrame" then
		o.BorderSizePixel = 0
	end
	if class == "TextLabel" or class == "TextButton" then
		o.BackgroundTransparency = 1
		o.TextColor3 = WHITE
		o.Font = FONT_B
		o.TextScaled = true
		o.Text = ""
	end
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function round(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = o
	return c
end

local function outline(o, col, tr, th)
	local s = Instance.new("UIStroke")
	s.Color = col or WHITE
	s.Transparency = tr or 0.88
	s.Thickness = th or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = o
	return s
end

local function maxText(o, n)
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = n
	c.Parent = o
end

local function panel(parent, props)
	local f = new("Frame", parent, props)
	f.BackgroundColor3 = props.BackgroundColor3 or PANEL
	f.BackgroundTransparency = props.BackgroundTransparency or 0.06
	round(f, props.radius or 14)
	outline(f)
	return f
end

-- Большая кнопка: цветная полоса слева, заголовок и подпись
local function bigButton(parent, y, color, title, sub)
	local b = new("TextButton", parent, {
		Position = UDim2.new(0, 0, 0, y),
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundTransparency = 0,
		BackgroundColor3 = PANEL2,
		AutoButtonColor = true,
		TextScaled = false,
	})
	round(b, 10)
	outline(b, color, 0.6)
	local bar = new("Frame", b, { Size = UDim2.new(0, 6, 1, -16), Position = UDim2.new(0, 10, 0, 8), BackgroundColor3 = color })
	round(bar, 3)
	local t = new("TextLabel", b, { Position = UDim2.new(0, 26, 0, 9), Size = UDim2.new(1, -40, 0, 24), Font = FONT_T,
		Text = title, TextXAlignment = Enum.TextXAlignment.Left })
	maxText(t, 22)
	local s = new("TextLabel", b, { Position = UDim2.new(0, 26, 0, 34), Size = UDim2.new(1, -40, 0, 15), Font = FONT_R,
		Text = sub, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })
	maxText(s, 14)
	return b, t, s
end

local function smallButton(parent, props, text, color)
	local b = new("TextButton", parent, props)
	b.BackgroundTransparency = 0
	b.BackgroundColor3 = color or PANEL2
	b.AutoButtonColor = true
	b.Font = FONT_T
	b.Text = text
	round(b, 8)
	outline(b, WHITE, 0.85)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 7)
	pad.PaddingBottom = UDim.new(0, 7)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = b
	return b
end

local function pill(parent, props, text, color)
	local f = new("Frame", parent, props)
	f.BackgroundColor3 = color
	round(f, 999)
	local t = new("TextLabel", f, { Size = UDim2.new(1, -14, 1, -6), Position = UDim2.new(0, 7, 0, 3), Font = FONT_T,
		Text = text, TextColor3 = Color3.fromRGB(18, 18, 22) })
	return f, t
end

local function fmtTime(s)
	s = math.max(0, math.floor(s))
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

------------------------------------------------------------------------------------------
function Menu.new(hud)
	local self = setmetatable({}, Menu)
	self.player = Players.LocalPlayer
	self.hud = hud
	self.remote = Net.Get("Lobby")
	local gui = Instance.new("ScreenGui")
	gui.Name = "WrestleMenu"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = self.player:WaitForChild("PlayerGui")
	self.gui = gui
	-- масштаб под экран (телефон — меньше)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	self.scale = scale
	local function rescale()
		local cam = workspace.CurrentCamera
		local vs = cam and cam.ViewportSize or Vector2.new(1280, 720)
		scale.Scale = math.clamp(math.min(vs.Y / 780, vs.X / 1250), 0.55, 1.15)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
	self.menuClosed = false
	self.toasts = {}
	self:BuildLobby()
	self:BuildQueue()
	self:BuildBotPicker()
	self:BuildBoards()
	self:BuildLive()
	self:BuildChallenge()
	self:BuildIntro()
	self:BuildResult()
	self:BuildMatchBar()
	self:BuildPlaceCard()
	return self
end

function Menu:Send(...)
	self.remote:FireServer(...)
end

function Menu:Mode()
	return self.player:GetAttribute("Mode") or "loading"
end

------------------------------------------------------------------------------------------
-- Лобби
------------------------------------------------------------------------------------------
function Menu:BuildLobby()
	local root = new("Frame", self.gui, { Name = "Lobby", Position = UDim2.new(0, 24, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(350, 560), BackgroundTransparency = 1, Visible = false })
	self.lobby = root
	local logo = new("TextLabel", root, { Size = UDim2.new(1, 0, 0, 48), Font = FONT_T, Text = "FOLKSTYLE",
		TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = WHITE })
	local ls = Instance.new("UIStroke")
	ls.Thickness = 2
	ls.Transparency = 0.6
	ls.Parent = logo
	new("TextLabel", root, { Position = UDim2.new(0, 2, 0, 48), Size = UDim2.new(1, 0, 0, 15), Font = FONT_B,
		Text = "HIGH SCHOOL WRESTLING · 1 ON 1", TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left })

	-- карточка игрока
	local card = panel(root, { Position = UDim2.new(0, 0, 0, 74), Size = UDim2.new(1, 0, 0, 150) })
	self.avatar = new("ImageLabel", card, { Position = UDim2.new(0, 14, 0, 14), Size = UDim2.fromOffset(64, 64),
		BackgroundColor3 = PANEL2, Image = "" })
	round(self.avatar, 32)
	self.pName = new("TextLabel", card, { Position = UDim2.new(0, 90, 0, 14), Size = UDim2.new(1, -104, 0, 24), Font = FONT_T,
		Text = self.player.DisplayName, TextXAlignment = Enum.TextXAlignment.Left })
	maxText(self.pName, 22)
	local tierPill, tierText = pill(card, { Position = UDim2.new(0, 90, 0, 44), Size = UDim2.fromOffset(120, 22) }, "VARSITY", GOLD)
	self.tierPill, self.tierText = tierPill, tierText
	self.pRating = new("TextLabel", card, { Position = UDim2.new(0, 218, 0, 40), Size = UDim2.new(1, -232, 0, 30), Font = FONT_T,
		Text = "1000", TextXAlignment = Enum.TextXAlignment.Right })
	-- прогресс до следующего ранга
	local bar = new("Frame", card, { Position = UDim2.new(0, 14, 0, 90), Size = UDim2.new(1, -28, 0, 8), BackgroundColor3 = PANEL2 })
	round(bar, 4)
	self.tierFill = new("Frame", bar, { Size = UDim2.fromScale(0.3, 1), BackgroundColor3 = GOLD })
	round(self.tierFill, 4)
	self.tierNext = new("TextLabel", card, { Position = UDim2.new(0, 14, 0, 100), Size = UDim2.new(1, -28, 0, 13), Font = FONT_R,
		TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "" })
	-- статистика
	self.statCells = {}
	for i, k in ipairs({ "W-L", "PINS", "STREAK", "TD" }) do
		local x = (i - 1) / 4
		local v = new("TextLabel", card, { Position = UDim2.new(x, 14 - (i - 1) * 7, 0, 117), Size = UDim2.new(0.25, -10, 0, 18),
			Font = FONT_T, Text = "0", TextXAlignment = Enum.TextXAlignment.Left })
		new("TextLabel", card, { Position = UDim2.new(x, 14 - (i - 1) * 7, 0, 135), Size = UDim2.new(0.25, -10, 0, 10),
			Font = FONT_B, Text = k, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })
		self.statCells[k] = v
	end

	-- кнопки
	local y = 236
	self.bRanked, self.bRankedT, self.bRankedS = bigButton(root, y, GOLD, "RANKED 1v1", "vs a real wrestler · win rating")
	self.bPractice = bigButton(root, y + 66, BLUE, "PRACTICE", "vs bot · easy / medium / hard")
	self.bTutorial = bigButton(root, y + 132, GREEN, "TUTORIAL", "learn to wrestle in 3 minutes")
	local row = new("Frame", root, { Position = UDim2.new(0, 0, 0, y + 200), Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 })
	self.bBoards = smallButton(row, { Size = UDim2.new(0.5, -4, 1, 0) }, "LEADERBOARDS")
	self.bLive = smallButton(row, { Position = UDim2.new(0.5, 4, 0, 0), Size = UDim2.new(0.5, -4, 1, 0) }, "WATCH LIVE")
	self.offline = new("TextLabel", root, { Position = UDim2.new(0, 0, 0, y + 248), Size = UDim2.new(1, 0, 0, 28), Font = FONT_R,
		TextWrapped = true, TextColor3 = Color3.fromRGB(230, 170, 90), Visible = false,
		Text = "Stats are not saved: in Studio turn on Game Settings → Security → Enable Studio Access to API Services" })
	maxText(self.offline, 12)
	self.tip = new("TextLabel", root, { Position = UDim2.new(0, 0, 0, y + 280), Size = UDim2.new(1, 0, 0, 30), Font = FONT_R,
		TextWrapped = true, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Tip: step on a colored pad in the hall, or walk up to a player and press F to challenge them." })
	maxText(self.tip, 12)

	-- закрыть / открыть меню (чтобы погулять по лобби)
	self.bClose = smallButton(root, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 8), Size = UDim2.fromOffset(34, 34) }, "×")
	self.bOpen = smallButton(self.gui, { Position = UDim2.new(0, 16, 0, 16), Size = UDim2.fromOffset(96, 36), Visible = false }, "MENU", GOLD)
	self.bOpen.TextColor3 = Color3.fromRGB(20, 20, 24)

	self.bRanked.Activated:Connect(function()
		if self:Mode() == "queue" then
			self:Send("Cancel")
		else
			self:Send("Queue", "ranked")
		end
	end)
	self.bPractice.Activated:Connect(function()
		self:ShowModal(self.botPicker)
	end)
	self.bTutorial.Activated:Connect(function()
		self:Send("Tutorial")
	end)
	self.bBoards.Activated:Connect(function()
		self:ShowModal(self.boards)
		self:FillBoards()
	end)
	self.bLive.Activated:Connect(function()
		self:ShowModal(self.live)
		self:FillLive()
	end)
	self.bClose.Activated:Connect(function()
		self.menuClosed = true
	end)
	self.bOpen.Activated:Connect(function()
		self.menuClosed = false
	end)

	task.spawn(function()
		local ok, img = pcall(function()
			return Players:GetUserThumbnailAsync(self.player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		end)
		if ok and img then
			self.avatar.Image = img
		end
	end)
end

function Menu:RefreshProfile()
	local p = self.player
	local rating = p:GetAttribute("Rating") or Ranks.Start
	local tier, _, nextTier = Ranks.Tier(rating)
	self.tierText.Text = tier.name
	self.tierPill.BackgroundColor3 = tier.color
	self.tierPill.Size = UDim2.fromOffset(math.max(84, #tier.name * 10 + 24), 22)
	self.pRating.Text = tostring(rating)
	if nextTier then
		local lo = (tier.min == -math.huge) and (nextTier.min - 200) or tier.min
		local k = math.clamp((rating - lo) / math.max(nextTier.min - lo, 1), 0, 1)
		self.tierFill.Size = UDim2.fromScale(k, 1)
		self.tierFill.BackgroundColor3 = nextTier.color
		self.tierNext.Text = string.format("%d to %s", nextTier.min - rating, nextTier.name)
	else
		self.tierFill.Size = UDim2.fromScale(1, 1)
		self.tierFill.BackgroundColor3 = tier.color
		self.tierNext.Text = "Top rank — defend it!"
	end
	local ranked = p:GetAttribute("Ranked") or 0
	if ranked < Ranks.Placement then
		self.tierNext.Text = string.format("Placement: %d/%d ranked matches", ranked, Ranks.Placement)
	end
	self.statCells["W-L"].Text = string.format("%d-%d", p:GetAttribute("Wins") or 0, p:GetAttribute("Losses") or 0)
	self.statCells["PINS"].Text = tostring(p:GetAttribute("Pins") or 0)
	self.statCells["STREAK"].Text = tostring(p:GetAttribute("Streak") or 0)
	self.statCells["TD"].Text = tostring(p:GetAttribute("Takedowns") or 0)
	self.offline.Visible = p:GetAttribute("StatsOffline") == true
end

------------------------------------------------------------------------------------------
-- Очередь
------------------------------------------------------------------------------------------
function Menu:BuildQueue()
	local q = panel(self.gui, { Name = "Queue", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(420, 64), Visible = false })
	self.queue = q
	self.qTitle = new("TextLabel", q, { Position = UDim2.new(0, 16, 0, 10), Size = UDim2.new(1, -150, 0, 22), Font = FONT_T,
		Text = "FINDING OPPONENT", TextXAlignment = Enum.TextXAlignment.Left })
	self.qSub = new("TextLabel", q, { Position = UDim2.new(0, 16, 0, 36), Size = UDim2.new(1, -150, 0, 15), Font = FONT_R,
		Text = "0:00 · similar rating", TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })
	self.qCancel = smallButton(q, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(110, 38) }, "CANCEL", RED)
	self.qCancel.Activated:Connect(function()
		self:Send("Cancel")
	end)
	self.qBot = smallButton(self.gui, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 84), Size = UDim2.fromOffset(300, 36),
		Visible = false }, "NO ONE AROUND? PRACTICE vs BOT", BLUE)
	self.qBot.Activated:Connect(function()
		self:Send("Cancel")
		self:ShowModal(self.botPicker)
	end)
end

------------------------------------------------------------------------------------------
-- Модальные окна
------------------------------------------------------------------------------------------
function Menu:Modal(name, w, h, title)
	local back = new("TextButton", self.gui, { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0.45,
		BackgroundColor3 = Color3.new(0, 0, 0), AutoButtonColor = false, Visible = false, ZIndex = 10 })
	local p = panel(back, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, h), ZIndex = 11 })
	new("TextLabel", p, { Position = UDim2.new(0, 20, 0, 16), Size = UDim2.new(1, -80, 0, 26), Font = FONT_T, Text = title,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 12 })
	local x = smallButton(p, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(34, 34), ZIndex = 12 }, "×")
	x.Activated:Connect(function()
		back.Visible = false
	end)
	back.Activated:Connect(function()
		back.Visible = false
	end)
	return back, p
end

function Menu:ShowModal(m)
	for _, o in ipairs({ self.botPicker, self.boards, self.live }) do
		if o then
			o.Visible = (o == m)
		end
	end
end

function Menu:BuildBotPicker()
	local back, p = self:Modal("BotPicker", 520, 250, "PRACTICE vs BOT")
	self.botPicker = back
	local defs = {
		{ 1, "EASY", "Slow shots, forgiving. Learn the timing.", GREEN },
		{ 2, "MEDIUM", "Real reactions. Fakes and drives.", BLUE },
		{ 3, "HARD", "Fast, punishes mistakes. Good luck.", RED },
	}
	for i, d in ipairs(defs) do
		local b = new("TextButton", p, { Position = UDim2.new((i - 1) / 3, 20 - (i - 1) * 13, 0, 66), Size = UDim2.new(1 / 3, -20, 0, 160),
			BackgroundTransparency = 0, BackgroundColor3 = PANEL2, AutoButtonColor = true, ZIndex = 12, TextScaled = false })
		round(b, 12)
		outline(b, d[4], 0.5, 2)
		new("TextLabel", b, { Position = UDim2.new(0, 12, 0, 16), Size = UDim2.new(1, -24, 0, 30), Font = FONT_T, Text = d[2],
			TextColor3 = d[4], ZIndex = 13 })
		local t = new("TextLabel", b, { Position = UDim2.new(0, 12, 0, 56), Size = UDim2.new(1, -24, 0, 70), Font = FONT_R, Text = d[3],
			TextWrapped = true, TextColor3 = MUTED, ZIndex = 13, TextYAlignment = Enum.TextYAlignment.Top })
		maxText(t, 15)
		b.Activated:Connect(function()
			back.Visible = false
			self:Send("Queue", "bot", d[1])
		end)
	end
end

function Menu:BuildBoards()
	local back, p = self:Modal("Boards", 600, 520, "LEADERBOARDS")
	self.boards = back
	self.boardTab = "rating"
	local tabs = {
		{ "rating", "RATING" }, { "wins", "WINS" }, { "pins", "PINS" }, { "server", "THIS GYM" },
	}
	self.tabButtons = {}
	for i, t in ipairs(tabs) do
		local b = smallButton(p, { Position = UDim2.new((i - 1) / 4, 20 - (i - 1) * 10, 0, 60), Size = UDim2.new(0.25, -12, 0, 36), ZIndex = 12 }, t[2])
		b.Activated:Connect(function()
			self.boardTab = t[1]
			self:FillBoards()
		end)
		self.tabButtons[t[1]] = b
	end
	self.boardRows = {}
	for i = 1, 10 do
		local r = new("Frame", p, { Position = UDim2.new(0, 20, 0, 106 + (i - 1) * 36), Size = UDim2.new(1, -40, 0, 32),
			BackgroundColor3 = PANEL2, BackgroundTransparency = (i % 2 == 0) and 0.5 or 0.2, ZIndex = 12 })
		round(r, 6)
		local n = new("TextLabel", r, { Position = UDim2.new(0, 10, 0, 5), Size = UDim2.new(0, 34, 1, -10), Font = FONT_T,
			Text = tostring(i), ZIndex = 13, TextColor3 = (i == 1) and GOLD or ((i == 2) and Color3.fromRGB(200, 204, 212)
				or ((i == 3) and Color3.fromRGB(200, 140, 90) or MUTED)) })
		local name = new("TextLabel", r, { Position = UDim2.new(0, 52, 0, 6), Size = UDim2.new(0.6, -52, 1, -12), Font = FONT_B,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13 })
		local val = new("TextLabel", r, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 6), Size = UDim2.new(0.4, -12, 1, -12),
			Font = FONT_T, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 13 })
		self.boardRows[i] = { frame = r, name = name, val = val }
	end
	self.boardNote = new("TextLabel", p, { Position = UDim2.new(0, 20, 1, -40), Size = UDim2.new(1, -40, 0, 16), Font = FONT_R,
		TextColor3 = MUTED, ZIndex = 12, Text = "" })
	maxText(self.boardNote, 13)
end

function Menu:FillBoards()
	local folder = ReplicatedStorage:FindFirstChild("Leaderboards")
	local tab = self.boardTab
	for k, b in pairs(self.tabButtons) do
		b.BackgroundColor3 = (k == tab) and Color3.fromRGB(70, 74, 88) or PANEL2
	end
	local list = {}
	if folder then
		local ok, data = pcall(function()
			return HttpService:JSONDecode(folder:GetAttribute(tab) or "[]")
		end)
		if ok and type(data) == "table" then
			list = data
		end
	end
	local me = self.player.UserId
	for i, row in ipairs(self.boardRows) do
		local e = list[i]
		if e then
			row.name.Text = e.name or "?"
			if tab == "server" then
				row.val.Text = string.format("%s %d · %d-%d", e.tier or "", e.rating or 0, e.wins or 0, e.losses or 0)
			else
				row.val.Text = tostring(math.floor((e.value or 0) + 0.5))
			end
			row.frame.BackgroundColor3 = (e.id == me) and Color3.fromRGB(70, 60, 30) or PANEL2
		else
			row.name.Text = (i == 1) and "No results yet — be the first!" or ""
			row.val.Text = ""
			row.frame.BackgroundColor3 = PANEL2
		end
	end
	if tab == "server" then
		self.boardNote.Text = "Everyone in this server, by rating"
	elseif folder and folder:GetAttribute("Offline") then
		self.boardNote.Text = "Offline (Studio): showing players seen in this session"
	else
		self.boardNote.Text = "Global · all servers · updates every 2 minutes"
	end
end

function Menu:BuildLive()
	local back, p = self:Modal("Live", 560, 420, "WATCH LIVE")
	self.live = back
	self.liveRows = {}
	for i = 1, 7 do
		local r = new("Frame", p, { Position = UDim2.new(0, 20, 0, 64 + (i - 1) * 46), Size = UDim2.new(1, -40, 0, 40),
			BackgroundColor3 = PANEL2, BackgroundTransparency = 0.2, ZIndex = 12, Visible = false })
		round(r, 8)
		local loc = new("TextLabel", r, { Position = UDim2.new(0, 12, 0, 4), Size = UDim2.new(0.7, -12, 0, 14), Font = FONT_B,
			TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13 })
		local t = new("TextLabel", r, { Position = UDim2.new(0, 12, 0, 19), Size = UDim2.new(0.7, -12, 0, 17), Font = FONT_T,
			TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 13 })
		local b = smallButton(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(96, 30), ZIndex = 13 }, "WATCH", RED)
		self.liveRows[i] = { frame = r, loc = loc, text = t, button = b }
		b.Activated:Connect(function()
			local id = self.liveRows[i].id
			if id then
				back.Visible = false
				self:Send("Watch", id)
			end
		end)
	end
	self.liveEmpty = new("TextLabel", p, { Position = UDim2.new(0, 20, 0, 80), Size = UDim2.new(1, -40, 0, 20), Font = FONT_R,
		TextColor3 = MUTED, Text = "No matches right now", ZIndex = 12 })
end

function Menu:FillLive()
	local ok, list = pcall(function()
		return HttpService:JSONDecode(ReplicatedStorage:GetAttribute("LiveMatches") or "[]")
	end)
	if not ok or type(list) ~= "table" then
		list = {}
	end
	for i, row in ipairs(self.liveRows) do
		local e = list[i]
		row.frame.Visible = e ~= nil
		if e then
			row.id = e.id
			row.loc.Text = (e.loc or "") .. ((e.mode and e.mode ~= "") and ("  ·  " .. (MODE_TITLE[e.mode] or e.mode)) or "")
			row.text.Text = string.format("%s  %d : %d  %s", e.a or "?", e.sa or 0, e.sb or 0, e.b or "?")
		end
	end
	self.liveEmpty.Visible = #list == 0
end

------------------------------------------------------------------------------------------
-- Вызов
------------------------------------------------------------------------------------------
function Menu:BuildChallenge()
	local c = panel(self.gui, { Name = "Challenge", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 140),
		Size = UDim2.fromOffset(340, 124), Visible = false })
	self.chal = c
	outline(c, GOLD, 0.3, 2)
	self.chalText = new("TextLabel", c, { Position = UDim2.new(0, 16, 0, 12), Size = UDim2.new(1, -32, 0, 22), Font = FONT_T,
		TextXAlignment = Enum.TextXAlignment.Left })
	self.chalSub = new("TextLabel", c, { Position = UDim2.new(0, 16, 0, 36), Size = UDim2.new(1, -32, 0, 14), Font = FONT_R,
		TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = "Friendly match · no rating" })
	local yes = smallButton(c, { Position = UDim2.new(0, 16, 0, 62), Size = UDim2.new(0.5, -20, 0, 40) }, "ACCEPT", GREEN)
	local no = smallButton(c, { Position = UDim2.new(0.5, 4, 0, 62), Size = UDim2.new(0.5, -20, 0, 40) }, "DECLINE")
	self.chalBar = new("Frame", c, { Position = UDim2.new(0, 0, 1, -4), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = GOLD })
	yes.Activated:Connect(function()
		if self.chalFrom then
			self:Send("Answer", self.chalFrom, true)
		end
		c.Visible = false
	end)
	no.Activated:Connect(function()
		if self.chalFrom then
			self:Send("Answer", self.chalFrom, false)
		end
		c.Visible = false
	end)
end

------------------------------------------------------------------------------------------
-- Представление «VS»
------------------------------------------------------------------------------------------
function Menu:BuildIntro()
	local f = new("Frame", self.gui, { Name = "Intro", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 20 })
	self.intro = f
	self.introTop = new("TextLabel", f, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.16, 0), Size = UDim2.fromOffset(700, 22),
		Font = FONT_B, TextColor3 = GOLD, ZIndex = 21 })
	self.introVS = new("TextLabel", f, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(120, 70),
		Font = FONT_T, Text = "VS", ZIndex = 22 })
	local s = Instance.new("UIStroke")
	s.Thickness = 3
	s.Transparency = 0.3
	s.Parent = self.introVS
	local function card(side)
		local c = panel(f, { AnchorPoint = Vector2.new(side < 0 and 1 or 0, 0.5), Position = UDim2.new(0.5, side * 70, 0.4, 0),
			Size = UDim2.fromOffset(330, 150), ZIndex = 21 })
		local stripe = new("Frame", c, { Size = UDim2.new(0, 8, 1, 0), Position = side < 0 and UDim2.new(1, -8, 0, 0) or UDim2.new(0, 0, 0, 0),
			BackgroundColor3 = side < 0 and Color3.fromRGB(176, 40, 46) or Color3.fromRGB(46, 84, 170), ZIndex = 22 })
		local align = side < 0 and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		local name = new("TextLabel", c, { Position = UDim2.new(0, 24, 0, 18), Size = UDim2.new(1, -48, 0, 32), Font = FONT_T, TextXAlignment = align, ZIndex = 22 })
		local tier = new("TextLabel", c, { Position = UDim2.new(0, 24, 0, 58), Size = UDim2.new(1, -48, 0, 20), Font = FONT_T, TextXAlignment = align, ZIndex = 22 })
		local rec = new("TextLabel", c, { Position = UDim2.new(0, 24, 0, 86), Size = UDim2.new(1, -48, 0, 16), Font = FONT_B, TextColor3 = MUTED,
			TextXAlignment = align, ZIndex = 22 })
		local corner = new("TextLabel", c, { Position = UDim2.new(0, 24, 0, 112), Size = UDim2.new(1, -48, 0, 14), Font = FONT_B,
			TextColor3 = side < 0 and Color3.fromRGB(230, 110, 110) or Color3.fromRGB(120, 160, 240), TextXAlignment = align, ZIndex = 22,
			Text = side < 0 and "RED ANKLET" or "GREEN ANKLET" })
		local _ = stripe
		return { frame = c, name = name, tier = tier, rec = rec, corner = corner, side = side }
	end
	self.cardA = card(-1)
	self.cardB = card(1)
end

local function fillCard(card, model)
	local plr = model and Players:GetPlayerFromCharacter(model)
	if plr then
		local r = plr:GetAttribute("Rating") or Ranks.Start
		local t = Ranks.Tier(r)
		card.name.Text = plr.DisplayName
		card.tier.Text = Ranks.Label(r)
		card.tier.TextColor3 = t.color
		card.rec.Text = string.format("%d-%d  ·  %d pins", plr:GetAttribute("Wins") or 0, plr:GetAttribute("Losses") or 0, plr:GetAttribute("Pins") or 0)
	else
		card.name.Text = model and (model:GetAttribute("DisplayName") or "SPARRING BOT") or "?"
		card.tier.Text = "SPARRING PARTNER"
		card.tier.TextColor3 = MUTED
		card.rec.Text = "practice"
	end
end

function Menu:ShowIntro(ev)
	local char = self.player.Character
	if not char or (ev.a ~= char and ev.b ~= char) then
		return
	end
	local loc = ev.loc and Locations.ById[ev.loc]
	self.introTop.Text = (MODE_TITLE[ev.mode] or "MATCH") .. "  ·  " .. (loc and loc.title or "")
	fillCard(self.cardA, ev.a)
	fillCard(self.cardB, ev.b)
	local f = self.intro
	f.Visible = true
	for _, c in ipairs({ self.cardA, self.cardB }) do
		local fin = UDim2.new(0.5, c.side * 70, 0.4, 0)
		c.frame.Position = UDim2.new(0.5 + c.side * 0.5, c.side * 70, 0.4, 0)
		TweenService:Create(c.frame, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Position = fin }):Play()
	end
	self.introVS.TextTransparency = 1
	TweenService:Create(self.introVS, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.35), { TextTransparency = 0 }):Play()
	local token = {}
	self.introToken = token
	task.delay(math.max(1.2, (ev.dur or 3) - 0.3), function()
		if self.introToken == token then
			f.Visible = false
		end
	end)
end

------------------------------------------------------------------------------------------
-- Итоги
------------------------------------------------------------------------------------------
function Menu:BuildResult()
	local back = new("Frame", self.gui, { Name = "Result", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.5, Visible = false, ZIndex = 30 })
	self.result = back
	local p = panel(back, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 430), ZIndex = 31 })
	self.rPanel = p
	self.rTitle = new("TextLabel", p, { Position = UDim2.new(0, 0, 0, 22), Size = UDim2.new(1, 0, 0, 54), Font = FONT_T, ZIndex = 32 })
	self.rHow = new("TextLabel", p, { Position = UDim2.new(0, 0, 0, 80), Size = UDim2.new(1, 0, 0, 20), Font = FONT_B, TextColor3 = MUTED, ZIndex = 32 })
	self.rScore = new("TextLabel", p, { Position = UDim2.new(0, 0, 0, 108), Size = UDim2.new(1, 0, 0, 40), Font = FONT_T, ZIndex = 32 })
	self.rOpp = new("TextLabel", p, { Position = UDim2.new(0, 0, 0, 150), Size = UDim2.new(1, 0, 0, 16), Font = FONT_R, TextColor3 = MUTED, ZIndex = 32 })
	-- рейтинг
	local rb = new("Frame", p, { Position = UDim2.new(0, 30, 0, 180), Size = UDim2.new(1, -60, 0, 70), BackgroundColor3 = PANEL2, ZIndex = 32 })
	round(rb, 10)
	self.rRatingBox = rb
	self.rRating = new("TextLabel", rb, { Position = UDim2.new(0, 16, 0, 10), Size = UDim2.new(0.6, -16, 0, 30), Font = FONT_T,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
	self.rDelta = new("TextLabel", rb, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 10), Size = UDim2.new(0.4, -16, 0, 30),
		Font = FONT_T, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 33 })
	self.rTier = new("TextLabel", rb, { Position = UDim2.new(0, 16, 0, 44), Size = UDim2.new(1, -32, 0, 16), Font = FONT_B,
		TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
	-- статистика
	self.rStats = {}
	for i, k in ipairs({ { "TD", "TAKEDOWNS" }, { "E", "ESCAPES" }, { "R", "REVERSALS" }, { "NF", "NEAR FALLS" } }) do
		local x = (i - 1) / 4
		local v = new("TextLabel", p, { Position = UDim2.new(x, 30 - (i - 1) * 15, 0, 264), Size = UDim2.new(0.25, -15, 0, 28), Font = FONT_T, ZIndex = 32 })
		new("TextLabel", p, { Position = UDim2.new(x, 30 - (i - 1) * 15, 0, 294), Size = UDim2.new(0.25, -15, 0, 12), Font = FONT_B,
			TextColor3 = MUTED, Text = k[2], ZIndex = 32 })
		self.rStats[k[1]] = v
	end
	self.rRematch = smallButton(p, { Position = UDim2.new(0, 30, 1, -88), Size = UDim2.new(0.5, -36, 0, 48), ZIndex = 32 }, "REMATCH", GOLD)
	self.rRematch.TextColor3 = Color3.fromRGB(20, 20, 24)
	self.rLobby = smallButton(p, { Position = UDim2.new(0.5, 6, 1, -88), Size = UDim2.new(0.5, -36, 0, 48), ZIndex = 32 }, "LOBBY")
	self.rNote = new("TextLabel", p, { Position = UDim2.new(0, 30, 1, -32), Size = UDim2.new(1, -60, 0, 14), Font = FONT_R, TextColor3 = MUTED, ZIndex = 32 })
	self.rBar = new("Frame", p, { Position = UDim2.new(0, 0, 1, -4), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = GOLD, ZIndex = 33 })
	self.rRematch.Activated:Connect(function()
		self:Send("Rematch")
		self.rRematch.Text = "WAITING..."
	end)
	self.rLobby.Activated:Connect(function()
		self.result.Visible = false
		self:Send("Lobby")
	end)
end

function Menu:ShowResult(ev)
	self.intro.Visible = false
	local win = ev.win
	self.rTitle.Text = win and "VICTORY" or "DEFEAT"
	self.rTitle.TextColor3 = win and GOLD or Color3.fromRGB(200, 120, 110)
	self.rHow.Text = (HOW[ev.how] or ev.how or "") .. "  ·  " .. (MODE_TITLE[ev.mode] or "")
	self.rScore.Text = string.format("%d  –  %d", ev.score and ev.score.me or 0, ev.score and ev.score.him or 0)
	self.rOpp.Text = "vs " .. (ev.opp or "?")
	if ev.ranked then
		self.rRatingBox.Visible = true
		local d = ev.delta or 0
		self.rDelta.Text = (d >= 0 and "+" or "") .. tostring(d)
		self.rDelta.TextColor3 = d >= 0 and GREEN or RED
		local t = Ranks.Tier(ev.rating)
		local txt = t.name
		if ev.promoted then
			txt = "PROMOTED TO " .. t.name .. "!"
		elseif ev.demoted then
			txt = "Dropped to " .. t.name
		end
		self.rTier.Text = txt .. ((ev.streak or 0) >= 2 and ("   ·   " .. ev.streak .. " WIN STREAK") or "")
		self.rTier.TextColor3 = t.color
		-- рейтинг «докручивается» до нового значения
		local from, to = ev.oldRating or ev.rating, ev.rating
		local t0 = os.clock()
		task.spawn(function()
			while os.clock() - t0 < 1.2 and self.result.Visible do
				local k = (os.clock() - t0) / 1.2
				k = 1 - (1 - k) ^ 3
				self.rRating.Text = "RATING " .. tostring(math.floor(from + (to - from) * k + 0.5))
				task.wait()
			end
			self.rRating.Text = "RATING " .. tostring(to)
		end)
		self.rRating.Text = "RATING " .. tostring(from)
	else
		self.rRatingBox.Visible = ev.mode ~= "tutorial"
		self.rRating.Text = (ev.mode == "bot") and "PRACTICE" or "FRIENDLY"
		self.rDelta.Text = "+" .. tostring(ev.mode == "bot" and (win and 15 or 5) or (win and 20 or 10)) .. " XP"
		self.rDelta.TextColor3 = GREEN
		self.rTier.Text = "No rating change"
		self.rTier.TextColor3 = MUTED
	end
	local st = ev.stats or {}
	for k, v in pairs(self.rStats) do
		v.Text = tostring(st[k] or 0)
	end
	self.rRematch.Text = "REMATCH"
	self.rRematch.Visible = ev.canRematch ~= false
	self.rNote.Text = ""
	self.result.Visible = true
	self.rPanel.Size = UDim2.fromOffset(520, 400)
	TweenService:Create(self.rPanel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(560, 430) }):Play()
	self.rEnd = os.clock() + (ev.time or 12)
	self.rDur = ev.time or 12
end

------------------------------------------------------------------------------------------
-- В матче: выйти; у зрителя: в лобби
------------------------------------------------------------------------------------------
function Menu:BuildMatchBar()
	self.bLeave = smallButton(self.gui, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 86), Size = UDim2.fromOffset(104, 32),
		Visible = false }, "LEAVE")
	local back, p = self:Modal("LeaveConfirm", 420, 190, "LEAVE THE MATCH?")
	self.leaveConfirm = back
	new("TextLabel", p, { Position = UDim2.new(0, 20, 0, 56), Size = UDim2.new(1, -40, 0, 40), Font = FONT_R, TextWrapped = true,
		TextColor3 = MUTED, Text = "Your opponent wins by forfeit. In ranked it counts as a loss.", ZIndex = 12 })
	local yes = smallButton(p, { Position = UDim2.new(0, 20, 1, -64), Size = UDim2.new(0.5, -26, 0, 44), ZIndex = 12 }, "LEAVE", RED)
	local no = smallButton(p, { Position = UDim2.new(0.5, 6, 1, -64), Size = UDim2.new(0.5, -26, 0, 44), ZIndex = 12 }, "STAY")
	yes.Activated:Connect(function()
		back.Visible = false
		self:Send("Leave")
	end)
	no.Activated:Connect(function()
		back.Visible = false
	end)
	self.bLeave.Activated:Connect(function()
		local f = self.hud and self.hud.folder
		local mode = f and f:GetAttribute("Mode") or ""
		if mode == "ranked" or mode == "friendly" then
			back.Visible = true
		else
			self:Send("Leave")
		end
	end)
	self.spec = panel(self.gui, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(360, 54), Visible = false })
	new("TextLabel", self.spec, { Position = UDim2.new(0, 16, 0, 10), Size = UDim2.new(0.5, 0, 0, 20), Font = FONT_T, Text = "● WATCHING",
		TextColor3 = RED, TextXAlignment = Enum.TextXAlignment.Left })
	new("TextLabel", self.spec, { Position = UDim2.new(0, 16, 0, 32), Size = UDim2.new(0.5, 0, 0, 13), Font = FONT_R, Text = "live from the stands",
		TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left })
	local b = smallButton(self.spec, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(150, 36) }, "BACK TO LOBBY")
	b.Activated:Connect(function()
		self:Send("Lobby")
	end)
end

-- Название места при входе в локацию
function Menu:BuildPlaceCard()
	local f = new("Frame", self.gui, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(700, 80),
		BackgroundTransparency = 1, Visible = false })
	self.place = f
	self.placeTitle = new("TextLabel", f, { Size = UDim2.new(1, 0, 0, 50), Font = FONT_T, TextTransparency = 1 })
	local s = Instance.new("UIStroke")
	s.Thickness = 2
	s.Transparency = 0.5
	s.Parent = self.placeTitle
	self.placeSub = new("TextLabel", f, { Position = UDim2.new(0, 0, 0, 54), Size = UDim2.new(1, 0, 0, 18), Font = FONT_B, TextColor3 = GOLD, TextTransparency = 1 })
end

function Menu:ShowPlace(loc)
	if loc.id == "lobby" then
		return
	end
	self.place.Visible = true
	self.placeTitle.Text = loc.title
	self.placeSub.Text = string.upper(loc.subtitle or "")
	for _, o in ipairs({ self.placeTitle, self.placeSub }) do
		o.TextTransparency = 1
		TweenService:Create(o, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
	end
	local token = {}
	self.placeToken = token
	task.delay(2.2, function()
		if self.placeToken ~= token then
			return
		end
		for _, o in ipairs({ self.placeTitle, self.placeSub }) do
			TweenService:Create(o, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		end
	end)
end

------------------------------------------------------------------------------------------
-- Всплывающие сообщения
------------------------------------------------------------------------------------------
function Menu:Toast(text)
	local t = panel(self.gui, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 132 + #self.toasts * 44),
		Size = UDim2.fromOffset(440, 38), ZIndex = 40 })
	local l = new("TextLabel", t, { Position = UDim2.new(0, 14, 0, 9), Size = UDim2.new(1, -28, 1, -18), Font = FONT_B, Text = text, ZIndex = 41 })
	local _ = l
	table.insert(self.toasts, t)
	task.delay(3.2, function()
		local i = table.find(self.toasts, t)
		if i then
			table.remove(self.toasts, i)
		end
		t:Destroy()
		for k, o in ipairs(self.toasts) do
			o.Position = UDim2.new(0.5, 0, 0, 132 + (k - 1) * 44)
		end
	end)
end

------------------------------------------------------------------------------------------
-- События от сервера
------------------------------------------------------------------------------------------
function Menu:OnLobbyEvent(ev)
	if type(ev) ~= "table" then
		return
	end
	if ev.type == "Toast" then
		self:Toast(ev.text or "")
	elseif ev.type == "Queue" then
		self.qOn = ev.on
		self.qT0 = ev.t0 or Net.Now()
		self.qBot.Visible = ev.on and ev.long == true
	elseif ev.type == "PickBot" then
		self.menuClosed = false
		self:ShowModal(self.botPicker)
	elseif ev.type == "OpenMenu" then
		self.menuClosed = false
		self.result.Visible = false
	elseif ev.type == "Result" then
		self:ShowResult(ev)
	elseif ev.type == "RematchAsk" then
		self.rNote.Text = (ev.name or "Opponent") .. " wants a rematch!"
	elseif ev.type == "OppLeft" then
		self.rRematch.Visible = false
		self.rNote.Text = (ev.name or "Opponent") .. " left the mat"
	elseif ev.type == "Rematch" then
		self.result.Visible = false
	elseif ev.type == "Challenge" then
		self.chalFrom = ev.from
		self.chalText.Text = (ev.name or "?") .. " challenges you!"
		self.chalSub.Text = Ranks.Label(ev.rating or Ranks.Start) .. "  ·  friendly match, no rating"
		self.chal.Visible = true
		self.chalT0 = os.clock()
	elseif ev.type == "State" then
		if ev.state ~= "match" then
			self.intro.Visible = false
		end
		if ev.state == "lobby" then
			self.result.Visible = false
		end
	end
end

-- События матча (общий канал Event): нужно только представление
function Menu:OnMatchEvent(ev)
	if ev.type == "Intro" then
		self:ShowIntro(ev)
	end
end

------------------------------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------------------------------
function Menu:Update(dt)
	local mode = self:Mode()
	local inLobby = (mode == "lobby" or mode == "queue")
	local modalOpen = self.botPicker.Visible or self.boards.Visible or self.live.Visible
	self.lobby.Visible = inLobby and not self.menuClosed
	self.bOpen.Visible = inLobby and self.menuClosed
	if self.lobby.Visible then
		self:RefreshProfile()
	end
	-- очередь
	local queued = (mode == "queue") and self.qOn
	self.queue.Visible = queued == true
	if queued then
		local secs = Net.Now() - (self.qT0 or Net.Now())
		local dots = string.rep(".", math.floor(os.clock() * 2) % 4)
		self.qTitle.Text = "FINDING OPPONENT" .. dots
		local range = 150 + 25 * secs
		self.qSub.Text = string.format("%s  ·  rating ±%d", fmtTime(secs), math.floor(range))
		self.bRankedT.Text = "SEARCHING... " .. fmtTime(secs)
		self.bRankedS.Text = "tap to cancel"
	else
		self.qBot.Visible = false
		self.bRankedT.Text = "RANKED 1v1"
		self.bRankedS.Text = "vs a real wrestler · win rating"
	end
	-- матч / зритель
	local inMatch = (mode == "match")
	self.bLeave.Visible = inMatch and not self.result.Visible
	self.spec.Visible = (mode == "spectate")
	if not inLobby and modalOpen then
		self:ShowModal(nil)
	end
	-- вызов: 15 с
	if self.chal.Visible then
		local k = 1 - (os.clock() - (self.chalT0 or 0)) / 15
		self.chalBar.Size = UDim2.new(math.clamp(k, 0, 1), 0, 0, 4)
		if k <= 0 or not inLobby then
			self.chal.Visible = false
		end
	end
	-- итоги: полоска времени
	if self.result.Visible and self.rEnd then
		local k = (self.rEnd - os.clock()) / math.max(self.rDur or 12, 1)
		self.rBar.Size = UDim2.new(math.clamp(k, 0, 1), 0, 0, 4)
	end
	-- живые матчи обновляем, пока окно открыто
	if self.live.Visible then
		self.liveAcc = (self.liveAcc or 0) + dt
		if self.liveAcc > 1 then
			self.liveAcc = 0
			self:FillLive()
		end
	end
	if self.boards.Visible then
		self.boardAcc = (self.boardAcc or 0) + dt
		if self.boardAcc > 2 then
			self.boardAcc = 0
			self:FillBoards()
		end
	end
end

return Menu
