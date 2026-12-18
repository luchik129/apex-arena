--!nonstrict
-- Интерфейс.
--  * 6 контекстных кнопок (A1 A2 A3 H D1 D2): надпись = ровно то, что сделает кнопка сейчас,
--    метка HOLD — у кнопок, которые надо держать; «NOW!» — когда открыто окно для рывка.
--  * Кольцо тайминга на лучшей защите, когда соперник проходит.
--  * Баннер позиции («HE HAS YOUR LEG — HIPS BACK!»), шкала борьбы с маятником окна.
--  * Табло: очки, период и время, выносливость, предупреждения за пассивность.
--  * Крупные подписи действий соперника его цветом, лента событий, счёт ниар-фолла.
--  * Окно выбора позиции (Top / Bottom / Neutral / Defer).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Net = require(Shared:WaitForChild("Net"))
local Context = require(Shared:WaitForChild("Context"))

local InputRemote = Net.Get("Input")

local HUD = {}
HUD.__index = HUD

local FONT = Enum.Font.GothamBlack
local FONT2 = Enum.Font.GothamBold
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = r or UDim.new(1, 0)
	c.Parent = obj
	return c
end

local function stroke(obj, th, col, tr)
	local s = Instance.new("UIStroke")
	s.Thickness = th or 2
	s.Color = col or BLACK
	s.Transparency = tr or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
	return s
end

local function textStroke(obj, th, tr)
	local s = Instance.new("UIStroke")
	s.Thickness = th or 2
	s.Color = BLACK
	s.Transparency = tr or 0.3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = obj
	return s
end

local function frame(parent, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for k, v in pairs(props) do
		f[k] = v
	end
	f.Parent = parent
	return f
end

local function text(parent, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = FONT
	t.TextColor3 = WHITE
	t.TextScaled = true
	for k, v in pairs(props) do
		t[k] = v
	end
	t.Parent = parent
	return t
end

local function fmtClock(s)
	s = math.max(0, s)
	local m = math.floor(s / 60)
	local r = math.floor(s - m * 60)
	return string.format("%d:%02d", m, r)
end

-- Раскладка кнопок: центр (в «юнитах» от правого нижнего угла), размер в юнитах.
-- Юнит = 12% высоты экрана на телефоне (не больше 90px), на ПК меньше. Меняй тут, если неудобно.
HUD.Layout = {
	{ slot = "D1", x = 1.0, y = 1.0, size = 1.35, color = Color3.fromRGB(40, 110, 220) },
	{ slot = "D2", x = 2.55, y = 0.72, size = 1.05, color = Color3.fromRGB(40, 150, 200) },
	{ slot = "A2", x = 2.3, y = 2.12, size = 1.05, color = Color3.fromRGB(205, 50, 50) },
	{ slot = "A1", x = 1.0, y = 2.6, size = 1.0, color = Color3.fromRGB(225, 110, 40) },
	{ slot = "A3", x = 3.5, y = 1.75, size = 0.95, color = Color3.fromRGB(190, 60, 120) },
	{ slot = "H", x = 3.9, y = 0.65, size = 1.1, color = Color3.fromRGB(60, 160, 90) },
}

local KIND_COLORS = {
	score = Color3.fromRGB(255, 215, 70),
	win = Color3.fromRGB(255, 215, 70),
	def = Color3.fromRGB(110, 190, 255),
	shot = Color3.fromRGB(255, 120, 90),
	hand = Color3.fromRGB(140, 235, 150),
	miss = Color3.fromRGB(200, 200, 200),
	info = WHITE,
	timing = Color3.fromRGB(255, 170, 60),
	fake = Color3.fromRGB(255, 230, 120),
	move = Color3.fromRGB(255, 255, 255),
	chance = Color3.fromRGB(120, 255, 160),
	danger = Color3.fromRGB(255, 90, 90),
	tired = Color3.fromRGB(255, 140, 60),
}

-- подписи действий соперника (чтобы было понятно, ЧТО он делает)
local CALLOUT = {
	SingleLeg = "SINGLE LEG!",
	DoubleLeg = "DOUBLE LEG!",
	HighCrotch = "HIGH CROTCH!",
	Fake = "FAKE",
	Sprawl = "SPRAWL",
	Downblock = "DOWNBLOCK",
	Snap = "SNAP DOWN",
	Reach = "REACHING",
	Parry = "PARRY",
	Clear = "CLEARS",
	StandUp = "STAND UP!",
	SitOut = "SIT-OUT!",
	Switch = "SWITCH!",
	Granby = "GRANBY ROLL!",
	HandControl = "HAND CONTROL",
	CutHands = "CUTS HANDS",
	TurnIn = "TURN IN",
	Breakdown = "BREAKDOWN",
	HalfNelson = "HALF NELSON!",
	Cradle = "CRADLE!",
	Tilt = "TILT!",
	MatReturn = "MAT RETURN!",
	Cut = "CUTS YOU LOOSE",
	Chain = "CHAINS SHOT",
	Whizzer = "WHIZZER",
	SpinBehind = "SPINS BEHIND!",
	ReShot = "RE-SHOT!",
	ClearHead = "CLEARS HEAD",
	HipHeist = "HIP HEIST",
	Release = "LETS GO",
}

function HUD.new()
	local self = setmetatable({}, HUD)
	self.player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "WrestleHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = self.player:WaitForChild("PlayerGui")
	self.gui = gui
	self.slotHandlers = {}
	self.heldSlots = {}
	self.ring = nil
	self.feed = {}
	self.choice = nil
	self.lastStateKey = ""
	self:BuildScoreboard()
	self:BuildPosition()
	self:BuildFeedback()
	self:BuildButtons()
	self:BuildChoice()
	self:BuildStick()
	return self
end

function HUD:SetVisuals(visuals)
	self.visuals = visuals
end

function HUD:OnSlot(fn)
	table.insert(self.slotHandlers, fn)
end

function HUD:FireSlot(slot, down)
	for _, f in ipairs(self.slotHandlers) do
		f(slot, down)
	end
end

-- подсветка нажатой кнопки (и с клавиатуры, и с экрана)
function HUD:SetHeld(slot, down)
	self.heldSlots[slot] = down and os.clock() or nil
end

------------------------------------------------------------------------------------------
-- Табло
------------------------------------------------------------------------------------------
function HUD:BuildScoreboard()
	local sb = frame(self.gui, {
		Name = "Scoreboard",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(440, 62),
		BackgroundColor3 = Color3.fromRGB(16, 16, 20),
		BackgroundTransparency = 0.15,
	})
	corner(sb, UDim.new(0, 10))
	self.scoreboard = sb
	local function side(x, col, align)
		local f = frame(sb, {
			Position = UDim2.new(x == 0 and 0 or 1, x == 0 and 4 or -4, 0, 4),
			AnchorPoint = Vector2.new(x, 0),
			Size = UDim2.new(0.39, -6, 1, -8),
			BackgroundColor3 = col,
		})
		corner(f, UDim.new(0, 8))
		local L = align == "L"
		local name = text(f, {
			Size = UDim2.new(0.66, -8, 0.4, 0),
			Position = UDim2.new(L and 0 or 0.34, 6, 0.06, 0),
			Font = FONT2,
			TextXAlignment = L and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
			Text = "",
		})
		local score = text(f, {
			Size = UDim2.new(0.32, 0, 0.92, 0),
			Position = UDim2.new(L and 0.68 or 0, 0, 0.04, 0),
			Text = "0",
		})
		local tag = text(f, {
			Size = UDim2.new(0.66, -8, 0.22, 0),
			Position = UDim2.new(L and 0 or 0.34, 6, 0.47, 0),
			Font = FONT2,
			TextTransparency = 0.2,
			TextXAlignment = L and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
			Text = "",
		})
		-- выносливость
		local stBack = frame(f, {
			Position = UDim2.new(L and 0 or 0.34, 6, 0.76, 0),
			Size = UDim2.new(0.66, -12, 0.13, 0),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = 0.45,
		})
		corner(stBack)
		local stFill = frame(stBack, {
			AnchorPoint = Vector2.new(L and 0 or 1, 0),
			Position = UDim2.fromScale(L and 0 or 1, 0),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(255, 220, 80),
		})
		corner(stFill)
		return { name = name, score = score, tag = tag, st = stFill }
	end
	self.sideA = side(0, Config.Colors.SingletA, "L")
	self.sideB = side(1, Config.Colors.SingletB, "R")

	-- центр: период и время
	self.period = text(sb, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.new(0.2, 0, 0.3, 0),
		Font = FONT2,
		TextTransparency = 0.15,
		Text = "P1",
	})
	self.clock = text(sb, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.32, 0),
		Size = UDim2.new(0.2, 0, 0.44, 0),
		Text = "2:00",
	})
	self.stall = text(sb, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.new(0.21, 0, 0.2, 0),
		Font = FONT2,
		TextColor3 = Color3.fromRGB(255, 200, 80),
		Text = "",
	})

	-- кнопки камеры и уровня бота
	local function smallButton(name, pos, label)
		local b = Instance.new("TextButton")
		b.Name = name
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = pos
		b.Size = UDim2.fromOffset(104, 32)
		b.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
		b.BackgroundTransparency = 0.2
		b.Font = FONT2
		b.TextScaled = true
		b.TextColor3 = WHITE
		b.Text = label
		b.AutoButtonColor = true
		b.Parent = self.gui
		corner(b, UDim.new(0, 8))
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.PaddingTop = UDim.new(0, 6)
		pad.PaddingBottom = UDim.new(0, 6)
		pad.Parent = b
		return b
	end
	self.camButton = smallButton("Cam", UDim2.new(1, -12, 0, 10), "CAM: 3RD")
	self.botButton = smallButton("Bot", UDim2.new(1, -12, 0, 48), "BOT: MED")

	self.isPC = UserInputService.KeyboardEnabled
	if self.isPC then
		self.hint = text(self.gui, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 12, 1, -10),
			Size = UDim2.fromOffset(560, 16),
			Font = FONT2,
			TextTransparency = 0.25,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "WASD move · buttons: J K L · E hand · SPACE (hold) · F · V camera · RMB look",
		})
	end
end

local BOT_NAMES = { "EASY", "MED", "HARD" }

function HUD:BindMatch(folder, myCorner)
	if self.matchConn then
		for _, c in ipairs(self.matchConn) do
			c:Disconnect()
		end
	end
	self.matchConn = {}
	self.folder = folder
	self.myCorner = myCorner
	if not folder then
		return
	end
	local function refresh()
		self.sideA.name.Text = folder:GetAttribute("NameA") or ""
		self.sideB.name.Text = folder:GetAttribute("NameB") or ""
		self.sideA.score.Text = tostring(folder:GetAttribute("ScoreA") or 0)
		self.sideB.score.Text = tostring(folder:GetAttribute("ScoreB") or 0)
		self.sideA.tag.Text = (myCorner == "A") and "YOU · RED" or "RED ANKLET"
		self.sideB.tag.Text = (myCorner == "B") and "YOU · GREEN" or "GREEN ANKLET"
		local lvl = folder:GetAttribute("BotLevel") or 2
		self.botButton.Text = "BOT: " .. (BOT_NAMES[lvl] or "MED")
		self.botButton.Visible = folder:GetAttribute("HasBot") == true
		local adv = (folder:GetAttribute("Adv") or 0) / 100
		local w = math.abs(adv) * 0.5
		self.advFill.Size = UDim2.fromScale(w, 1)
		self.advFill.Position = UDim2.fromScale(adv >= 0 and 0.5 - w or 0.5, 0.5)
		self.advFill.BackgroundColor3 = adv >= 0 and Config.Colors.SingletA or Config.Colors.SingletB
		local sa, sbb = folder:GetAttribute("StallA") or 0, folder:GetAttribute("StallB") or 0
		local parts = {}
		if sa > 0 then
			table.insert(parts, "◀ STALL " .. sa)
		end
		if sbb > 0 then
			table.insert(parts, "STALL " .. sbb .. " ▶")
		end
		self.stall.Text = table.concat(parts, "  ")
	end
	table.insert(self.matchConn, folder.AttributeChanged:Connect(refresh))
	refresh()
end

------------------------------------------------------------------------------------------
-- Позиция: баннер, шкала борьбы, контроль рук, ниар-фолл
------------------------------------------------------------------------------------------
function HUD:BuildPosition()
	self.banner = text(self.gui, {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 76),
		Size = UDim2.fromOffset(520, 26),
		Text = "",
	})
	textStroke(self.banner, 2, 0.2)

	-- шкала контроля рук (нейтраль)
	local bar = frame(self.gui, {
		Name = "AdvBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 106),
		Size = UDim2.fromOffset(300, 10),
		BackgroundColor3 = Color3.fromRGB(30, 30, 36),
		BackgroundTransparency = 0.2,
	})
	corner(bar)
	self.advBar = bar
	self.advFill = frame(bar, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Config.Colors.SingletA,
	})
	corner(self.advFill)
	frame(bar, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 1, 6), BackgroundColor3 = WHITE })
	self.gripText = text(self.gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 119),
		Size = UDim2.fromOffset(360, 15),
		Font = FONT2,
		TextTransparency = 0.1,
		Text = "HAND CONTROL",
	})
	textStroke(self.gripText, 1.5, 0.4)

	-- шкала борьбы в позиции: слева — ты, справа — он. Маятник показывает «окно».
	local mb = frame(self.gui, {
		Name = "Battle",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 106),
		Size = UDim2.fromOffset(340, 22),
		BackgroundColor3 = Color3.fromRGB(30, 30, 36),
		BackgroundTransparency = 0.15,
		Visible = false,
	})
	corner(mb, UDim.new(0, 6))
	self.battle = mb
	self.mineFill = frame(mb, {
		Size = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = Color3.fromRGB(80, 200, 120),
	})
	corner(self.mineFill, UDim.new(0, 6))
	frame(mb, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 1, 6), BackgroundColor3 = WHITE, BackgroundTransparency = 0.3 })
	self.meterText = text(mb, {
		Size = UDim2.fromScale(1, 0.8),
		Position = UDim2.fromScale(0, 0.1),
		Font = FONT2,
		Text = "",
	})
	textStroke(self.meterText, 1.5, 0.3)
	-- маятник окна
	local sw = frame(self.gui, {
		Name = "Sway",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 131),
		Size = UDim2.fromOffset(220, 12),
		BackgroundColor3 = Color3.fromRGB(30, 30, 36),
		BackgroundTransparency = 0.3,
		Visible = false,
	})
	corner(sw)
	self.sway = sw
	local op = Config.Battle and Config.Battle.Opening or 0.45
	local zw = (1 - op) / 2
	self.zoneL = frame(sw, { Size = UDim2.fromScale(zw, 1), BackgroundColor3 = Color3.fromRGB(80, 200, 120), BackgroundTransparency = 0.4 })
	corner(self.zoneL)
	self.zoneR = frame(sw, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromScale(zw, 1), BackgroundColor3 = Color3.fromRGB(220, 80, 80), BackgroundTransparency = 0.4 })
	corner(self.zoneR)
	self.needle = frame(sw, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 6, 1, 8), BackgroundColor3 = WHITE })
	corner(self.needle, UDim.new(0, 3))
	self.swayText = text(self.gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 145),
		Size = UDim2.fromOffset(300, 14),
		Font = FONT2,
		Text = "",
		Visible = false,
	})
	textStroke(self.swayText, 1.5, 0.3)

	-- счёт ниар-фолла
	self.nf = text(self.gui, {
		Name = "NearFall",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.24),
		Size = UDim2.fromOffset(300, 54),
		Text = "",
		TextColor3 = Color3.fromRGB(255, 215, 70),
		Visible = false,
	})
	textStroke(self.nf, 3, 0.1)
end

------------------------------------------------------------------------------------------
-- Всплывающие надписи, лента, затемнение
------------------------------------------------------------------------------------------
function HUD:BuildFeedback()
	self.big = text(self.gui, {
		Name = "Big",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.33),
		Size = UDim2.fromScale(0.6, 0.09),
		Text = "",
		TextTransparency = 1,
		ZIndex = 5,
	})
	textStroke(self.big, 3, 0.2)
	self.small = text(self.gui, {
		Name = "Small",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.3, 0.045),
		Text = "",
		TextTransparency = 1,
		ZIndex = 5,
	})
	textStroke(self.small, 2, 0.3)
	-- что делает соперник — его цветом, слева от центра
	self.callout = text(self.gui, {
		Name = "Callout",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.34, 0.06),
		Text = "",
		TextTransparency = 1,
		ZIndex = 5,
	})
	textStroke(self.callout, 3, 0.1)
	-- лента событий
	local feed = frame(self.gui, {
		Name = "Feed",
		Position = UDim2.new(0, 12, 0, 150),
		Size = UDim2.fromOffset(240, 120),
		BackgroundTransparency = 1,
	})
	local lay = Instance.new("UIListLayout")
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Padding = UDim.new(0, 2)
	lay.Parent = feed
	self.feedFrame = feed
	self.feedN = 0
	self.fade = frame(self.gui, {
		Name = "Fade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BLACK,
		BackgroundTransparency = 1,
		ZIndex = 10,
	})
end

function HUD:Pop(label, msg, color, dur)
	self.baseSize = self.baseSize or {}
	local base = self.baseSize[label]
	if not base then
		base = label.Size
		self.baseSize[label] = base
	end
	label.Text = msg
	label.TextColor3 = color or WHITE
	label.TextTransparency = 0
	local s = label:FindFirstChildOfClass("UIStroke")
	if s then
		s.Transparency = 0.2
	end
	label.Size = UDim2.new(base.X.Scale * 1.3, base.X.Offset * 1.3, base.Y.Scale * 1.3, base.Y.Offset * 1.3)
	TweenService:Create(label, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = base }):Play()
	local tok = (label:GetAttribute("Token") or 0) + 1
	label:SetAttribute("Token", tok)
	task.delay(dur or 1.1, function()
		if label:GetAttribute("Token") == tok then
			TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			if s then
				TweenService:Create(s, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			end
		end
	end)
end

function HUD:Feed(msg, color)
	self.feedN = self.feedN + 1
	local t = text(self.feedFrame, {
		Size = UDim2.new(1, 0, 0, 16),
		Font = FONT2,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = color or WHITE,
		Text = msg,
		LayoutOrder = self.feedN,
	})
	textStroke(t, 1.5, 0.3)
	table.insert(self.feed, t)
	while #self.feed > 6 do
		table.remove(self.feed, 1):Destroy()
	end
	task.delay(6, function()
		if t.Parent then
			TweenService:Create(t, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
			task.delay(0.7, function()
				for i, x in ipairs(self.feed) do
					if x == t then
						table.remove(self.feed, i)
						break
					end
				end
				t:Destroy()
			end)
		end
	end)
end

function HUD:MyModels()
	local char = self.player.Character
	local ov = char and char:FindFirstChild("Opponent")
	local opp = ov and ov.Value or nil
	if opp and not opp.Parent then
		opp = nil
	end
	self.opp = opp
	return char, opp
end

function HUD:OppColor()
	return (self.myCorner == "A") and Color3.fromRGB(110, 160, 255) or Color3.fromRGB(255, 100, 110)
end

function HUD:OnEvent(ev)
	local char = self.player.Character
	if not char or char:GetAttribute("MatchId") ~= ev.m then
		return
	end
	local mine = (ev.w == char)
	if ev.type == "Fx" then
		local col = KIND_COLORS[ev.kind] or WHITE
		if ev.kind == "timing" or ev.kind == "tired" then
			if mine then
				self:Pop(self.small, ev.text, col, 0.9)
			end
		elseif ev.kind == "hand" or ev.kind == "fake" or ev.kind == "move" then
			self:Pop(self.small, ev.text, col, 0.8)
		else
			self:Pop(self.big, ev.text, col, 1.3)
		end
		if ev.kind == "score" or ev.kind == "win" or ev.kind == "info" then
			local who = ev.w and (ev.w == char and "YOU" or (ev.w:GetAttribute("DisplayName") or "HIM")) or nil
			self:Feed((who and (who .. ": ") or "") .. ev.text, col)
		end
	elseif ev.type == "Act" then
		if not mine and ev.w then
			local label = CALLOUT[ev.a]
			if Moves.Shots[ev.a] then
				self:Pop(self.callout, "HE SHOOTS: " .. label, self:OppColor(), 0.9)
				self:StartRing(ev.a, ev.t0, ev.speed or 1)
			elseif ev.a == "Fake" then
				self:Pop(self.callout, "FAKE!", Color3.fromRGB(255, 230, 120), 0.6)
				self.ring = nil
			elseif label and (ev.a == "Snap" or ev.a == "Sprawl" or ev.a == "Downblock") then
				self:Pop(self.callout, label, self:OppColor(), 0.6)
			end
		end
	elseif ev.type == "Mv" then
		if not mine and ev.w then
			local label = CALLOUT[ev.a] or string.upper(ev.a)
			self:Pop(self.callout, "HE: " .. label, self:OppColor(), 0.9)
		end
	elseif ev.type == "Reject" then
		local b = self.buttons[ev.slot]
		if b then
			b.rejectUntil = os.clock() + 0.3
		end
		if ev.why and ev.why ~= "" then
			self:Pop(self.small, ev.why, Color3.fromRGB(255, 120, 120), 0.6)
		end
	elseif ev.type == "Choice" then
		self:ShowChoice(ev)
	elseif ev.type == "Reset" then
		self.ring = nil
		TweenService:Create(self.fade, TweenInfo.new(0.35), { BackgroundTransparency = 0.05 }):Play()
	elseif ev.type == "Neutral" or (ev.type == "Pos" and ev.ready) then
		TweenService:Create(self.fade, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
	elseif ev.type == "Pos" then
		self.ring = nil
	end
end

------------------------------------------------------------------------------------------
-- Кнопки
------------------------------------------------------------------------------------------
function HUD:BuildButtons()
	local holder = frame(self.gui, {
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
	})
	self.buttonHolder = holder
	self.buttons = {}
	for _, def in ipairs(HUD.Layout) do
		local b = Instance.new("TextButton")
		b.Name = def.slot
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.BackgroundColor3 = def.color
		b.BackgroundTransparency = 0.15
		b.AutoButtonColor = false
		b.Text = ""
		b.Parent = holder
		corner(b)
		local st = stroke(b, 2, WHITE, 0.55)
		local label = text(b, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.78, 0.4),
			Text = "",
		})
		textStroke(label, 1.5, 0.5)
		local holdTag = text(b, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0.86),
			Size = UDim2.fromScale(0.5, 0.15),
			Font = FONT2,
			TextColor3 = Color3.fromRGB(255, 240, 160),
			Text = "HOLD",
			Visible = false,
		})
		local key = text(b, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.1),
			Size = UDim2.fromScale(0.4, 0.15),
			Font = FONT2,
			TextTransparency = 0.25,
			Text = UserInputService.KeyboardEnabled and ("[" .. Context.Keys[def.slot] .. "]") or "",
		})
		local now = text(b, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, -2),
			Size = UDim2.fromScale(0.8, 0.26),
			TextColor3 = Color3.fromRGB(120, 255, 160),
			Text = "NOW!",
			Visible = false,
		})
		textStroke(now, 2, 0.1)
		-- заполнение при удержании «до срабатывания»
		local fill = frame(b, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.6,
			ZIndex = 0,
		})
		corner(fill)
		local item = { button = b, def = def, label = label, holdTag = holdTag, key = key, now = now, stroke = st, fill = fill }
		self.buttons[def.slot] = item
		local activeInput = nil
		b.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
				if activeInput then
					return
				end
				activeInput = io
				self:SetHeld(def.slot, true)
				self:FireSlot(def.slot, true)
			end
		end)
		local function finish(io)
			if activeInput and io == activeInput then
				activeInput = nil
				self:SetHeld(def.slot, false)
				self:FireSlot(def.slot, false)
			end
		end
		-- отпускание ловим глобально: палец мог уехать с кнопки
		UserInputService.InputEnded:Connect(finish)
		UserInputService.TouchEnded:Connect(finish)
	end
	local function layout()
		local cam = workspace.CurrentCamera
		local vs = cam and cam.ViewportSize or Vector2.new(1280, 720)
		local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		local u = touch and math.min(vs.Y * 0.12, 90) or math.min(vs.Y * 0.085, 64)
		for _, item in pairs(self.buttons) do
			local d = item.def
			item.button.Size = UDim2.fromOffset(u * d.size, u * d.size)
			item.button.Position = UDim2.new(1, -(d.x * u + 10), 1, -(d.y * u + 10))
		end
	end
	layout()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end
end

-- Кольцо тайминга: сжимается к моменту, когда нужно нажать лучшую защиту
function HUD:StartRing(shotName, t0, speed)
	if not Config.ShowTimingRing then
		return
	end
	local m = Moves.Shots[shotName]
	if not m then
		return
	end
	local best, size = nil, -1
	for name, win in pairs(m.defense) do
		if win.early - win.late > size then
			best, size = name, win.early - win.late
		end
	end
	local contact = t0 + (m.windup + m.shoot) / math.max(speed, 0.1)
	local win = m.defense[best]
	self.ring = {
		slot = (best == "Sprawl") and "D1" or "D2",
		t0 = t0,
		contact = contact,
		pFrom = contact - win.perfect[2],
		pTo = contact - win.perfect[1],
		name = best,
	}
	if not self.ringFrame then
		local r = frame(self.buttonHolder, {
			Name = "Ring",
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			ZIndex = 4,
		})
		corner(r)
		self.ringStroke = stroke(r, 4, WHITE, 0)
		self.ringFrame = r
	end
end

function HUD:UpdateRing(now)
	local r = self.ring
	local f = self.ringFrame
	if not f then
		return
	end
	if not r or now > r.contact + 0.1 then
		f.Visible = false
		self.ring = nil
		return
	end
	local item = self.buttons[r.slot]
	local b = item.button
	f.Visible = true
	f.Position = b.Position
	local mid = (r.pFrom + r.pTo) / 2
	local k = math.clamp((mid - now) / math.max(mid - r.t0, 0.05), 0, 1) -- 1 -> 0 к центру окна
	local base = b.AbsoluteSize.X
	local s = base * (1 + 1.4 * k)
	f.Size = UDim2.fromOffset(s, s)
	if now >= r.pFrom and now <= r.pTo then
		self.ringStroke.Color = Color3.fromRGB(90, 255, 120)
		self.ringStroke.Thickness = 7
	elseif now > r.pTo then
		self.ringStroke.Color = Color3.fromRGB(255, 90, 90)
		self.ringStroke.Thickness = 4
	else
		self.ringStroke.Color = WHITE
		self.ringStroke.Thickness = 4
	end
end

------------------------------------------------------------------------------------------
-- Выбор позиции (2-й и 3-й периоды)
------------------------------------------------------------------------------------------
function HUD:BuildChoice()
	local f = frame(self.gui, {
		Name = "Choice",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromOffset(420, 150),
		BackgroundColor3 = Color3.fromRGB(16, 16, 20),
		BackgroundTransparency = 0.1,
		Visible = false,
		ZIndex = 20,
	})
	corner(f, UDim.new(0, 12))
	self.choiceFrame = f
	self.choiceTitle = text(f, {
		Position = UDim2.new(0, 10, 0, 8),
		Size = UDim2.new(1, -20, 0, 26),
		Text = "CHOOSE POSITION",
		ZIndex = 21,
	})
	local row = frame(f, {
		Position = UDim2.new(0, 10, 0, 46),
		Size = UDim2.new(1, -20, 0, 70),
		BackgroundTransparency = 1,
		ZIndex = 21,
	})
	local lay = Instance.new("UIListLayout")
	lay.FillDirection = Enum.FillDirection.Horizontal
	lay.HorizontalAlignment = Enum.HorizontalAlignment.Center
	lay.Padding = UDim.new(0, 8)
	lay.Parent = row
	self.choiceButtons = {}
	local opts = {
		{ "Top", "TOP", Color3.fromRGB(200, 70, 60) },
		{ "Bottom", "BOTTOM", Color3.fromRGB(60, 120, 210) },
		{ "Neutral", "NEUTRAL", Color3.fromRGB(90, 90, 100) },
		{ "Defer", "DEFER", Color3.fromRGB(150, 120, 40) },
	}
	for i, o in ipairs(opts) do
		local b = Instance.new("TextButton")
		b.Name = o[1]
		b.Size = UDim2.fromOffset(92, 70)
		b.BackgroundColor3 = o[3]
		b.Font = FONT
		b.TextScaled = true
		b.TextColor3 = WHITE
		b.Text = o[2]
		b.LayoutOrder = i
		b.ZIndex = 22
		b.Parent = row
		corner(b, UDim.new(0, 10))
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.PaddingTop = UDim.new(0, 18)
		pad.PaddingBottom = UDim.new(0, 18)
		pad.Parent = b
		b.Activated:Connect(function()
			InputRemote:FireServer("Choose", o[1])
			f.Visible = false
		end)
		self.choiceButtons[o[1]] = b
	end
	self.choiceTimer = text(f, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.new(1, -20, 0, 18),
		Font = FONT2,
		TextTransparency = 0.2,
		Text = "",
		ZIndex = 21,
	})
end

function HUD:ShowChoice(ev)
	local char = self.player.Character
	if not ev.c then
		self.choice = nil
		self.choiceFrame.Visible = false
		return
	end
	self.choice = { mine = (ev.c == char), t0 = ev.t0 or Net.Now() }
	self.choiceFrame.Visible = true
	local row = self.choiceButtons.Top.Parent
	row.Visible = self.choice.mine
	self.choiceButtons.Defer.Visible = ev.canDefer == true
	self.choiceTitle.Text = self.choice.mine and "YOUR CHOICE: TOP · BOTTOM · NEUTRAL" or "OPPONENT IS CHOOSING…"
end

------------------------------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------------------------------
function HUD:Update(dt)
	local f = self.folder
	local char, opp = self:MyModels()
	local wrestling = f ~= nil and char ~= nil and char:GetAttribute("Wrestler") == true
	self.buttonHolder.Visible = wrestling
	self.scoreboard.Visible = f ~= nil
	if not wrestling then
		self.banner.Text = ""
		self.battle.Visible = false
		self.sway.Visible = false
		self.swayText.Visible = false
		self.advBar.Visible = false
		self.gripText.Visible = false
		self.nf.Visible = false
		return
	end
	local now = Net.Now()

	-- время
	local left = f:GetAttribute("ClockLeft") or 0
	if f:GetAttribute("Running") then
		left = left - (now - (f:GetAttribute("ClockStamp") or now))
	end
	self.clock.Text = fmtClock(left)
	self.clock.TextColor3 = f:GetAttribute("Running") and WHITE or Color3.fromRGB(255, 200, 80)
	self.period.Text = f:GetAttribute("Overtime") and "SV" or ("P" .. tostring(f:GetAttribute("Period") or 1))

	-- выносливость
	local function stam(model, side)
		local s = model and (model:GetAttribute("Stamina") or 100) or 100
		side.st.Size = UDim2.fromScale(math.clamp(s / 100, 0, 1), 1)
		side.st.BackgroundColor3 = (s < Config.Stamina.Gassed) and Color3.fromRGB(255, 70, 60)
			or (s < 40 and Color3.fromRGB(255, 150, 60) or Color3.fromRGB(255, 220, 80))
	end
	local mA = (self.myCorner == "A") and char or opp
	local mB = (self.myCorner == "B") and char or opp
	stam(mA, self.sideA)
	stam(mB, self.sideB)

	-- позиция и роль
	local state, role, vs = "Neutral", nil, nil
	if self.visuals then
		state, role, vs = self.visuals:StateOf(char)
	end
	local fstate = f:GetAttribute("State") or state
	if fstate == "Choice" or fstate == "Over" or fstate == "Stopped" then
		state = fstate
	end
	local sub = (vs and vs.sub) or f:GetAttribute("Sub")
	local kind = (vs and vs.kind) or f:GetAttribute("Kind")
	local info = { sub = sub ~= "" and sub or nil, kind = kind ~= "" and kind or nil }
	if state == "Neutral" then
		info.grip = char:GetAttribute("Grip") or ""
		info.oppGrip = opp and (opp:GetAttribute("Grip") or "") or ""
		if opp and self.visuals then
			local name, t = self.visuals:TrackName(opp)
			info.oppReaching = (name == "Reach" and t <= Config.Hands.ParryTo)
			info.oppSnapping = (name == "Snap" and t <= Config.Hands.SnapTime)
		end
	end
	local ctx = Context.Get(state, role, info)

	-- баннер
	local bannerText = ""
	local bannerCol = WHITE
	if state == "Neutral" then
		bannerText = ""
	elseif state == "Choice" or state == "Stopped" or state == "Trans" then
		bannerText = (state == "Choice") and "CHOICE OF POSITION" or ""
	elseif state == "Over" then
		bannerText = (f:GetAttribute("Result") or "")
	else
		bannerText = Context.Banner(state, role, info)
		bannerCol = (role == "o") and Color3.fromRGB(130, 255, 160) or Color3.fromRGB(255, 170, 90)
	end
	self.banner.Text = bannerText
	self.banner.TextColor3 = bannerCol

	-- нейтраль: контроль рук + хваты
	local neutral = (state == "Neutral")
	self.advBar.Visible = neutral
	self.gripText.Visible = neutral
	if neutral then
		local g1 = (info.grip ~= "" and string.upper(info.grip)) or "—"
		local g2 = (info.oppGrip ~= "" and string.upper(info.oppGrip)) or "—"
		self.gripText.Text = "YOU: " .. g1 .. "   ·   HIM: " .. g2
	end

	-- шкала борьбы
	local battle = (state == "Leg" or state == "Front" or state == "Mat" or state == "Exposure")
	self.battle.Visible = battle
	self.sway.Visible = battle
	self.swayText.Visible = battle
	local myOpening = false
	if battle and role then
		local m = f:GetAttribute("Meter") or 0.5
		self.mShown = self.mShown and (self.mShown + (m - self.mShown) * math.min(1, dt * 10)) or m
		local mine = (role == "o") and self.mShown or (1 - self.mShown)
		self.mineFill.Size = UDim2.fromScale(math.clamp(mine, 0, 1), 1)
		self.mineFill.BackgroundColor3 = mine >= 0.5 and Color3.fromRGB(80, 200, 120) or Color3.fromRGB(230, 120, 60)
		local goal = ({
			Leg = { o = "TAKEDOWN ▶", d = "◀ SPRAWL OUT" },
			Front = { o = "GO BEHIND ▶", d = "◀ GET HEAD OUT" },
			Mat = { o = "BREAK HIM ▶", d = "◀ GET OUT" },
			Exposure = { o = "PIN ▶", d = "◀ OFF YOUR BACK" },
		})[state]
		self.meterText.Text = string.format("YOU %d%%  ·  %s", math.floor(mine * 100 + 0.5), goal and goal[role] or "")
		-- маятник: слева — твоё окно
		local sw = Context.Sway(now, f:GetAttribute("Seed") or 0)
		local mySw = (role == "o") and sw or -sw
		self.needle.Position = UDim2.fromScale(0.5 - 0.5 * mySw, 0.5)
		local op = Config.Battle.Opening
		myOpening = mySw > op
		local theirs = mySw < -op
		self.needle.BackgroundColor3 = myOpening and Color3.fromRGB(120, 255, 160) or (theirs and Color3.fromRGB(255, 90, 90) or WHITE)
		self.swayText.Text = myOpening and "YOUR OPENING — TAP NOW!" or (theirs and "HIS OPENING — HOLD!" or "")
		self.swayText.TextColor3 = myOpening and Color3.fromRGB(120, 255, 160) or Color3.fromRGB(255, 120, 110)
	end

	-- ниар-фолл
	local nfT0 = f:GetAttribute("NfT0") or 0
	if state == "Exposure" and nfT0 > 0 then
		local secs = math.floor(now - nfT0)
		self.nf.Visible = true
		self.nf.Text = "NEAR FALL · " .. tostring(math.max(1, secs))
	else
		self.nf.Visible = false
	end

	-- кнопки
	local clock = os.clock()
	for slot, item in pairs(self.buttons) do
		local e = ctx[slot]
		local b = item.button
		local heldAt = self.heldSlots[slot]
		if e then
			local l = e.l or ""
			item.label.Text = l
			item.holdTag.Visible = (e.hold ~= nil) or (e.trig ~= nil)
			item.holdTag.Text = (e.hold and e.a) and "TAP·HOLD" or "HOLD"
			b.BackgroundTransparency = heldAt and 0 or 0.15
			item.label.TextTransparency = 0
			local openTap = battle and myOpening and e.a ~= nil and not e.trig
			item.now.Visible = openTap
			if heldAt then
				item.stroke.Transparency = 0
				item.stroke.Thickness = 4
			elseif openTap then
				item.stroke.Transparency = 0
				item.stroke.Color = Color3.fromRGB(120, 255, 160)
				item.stroke.Thickness = 3 + math.sin(clock * 18) * 1.5
			else
				item.stroke.Transparency = 0.55
				item.stroke.Color = WHITE
				item.stroke.Thickness = 2
			end
			if e.trig and heldAt then
				item.fill.Size = UDim2.fromScale(1, math.clamp((clock - heldAt) / e.trig, 0, 1))
			else
				item.fill.Size = UDim2.fromScale(1, 0)
			end
		else
			item.label.Text = ""
			item.holdTag.Visible = false
			item.now.Visible = false
			b.BackgroundTransparency = 0.75
			item.stroke.Transparency = 0.85
			item.fill.Size = UDim2.fromScale(1, 0)
		end
		if item.rejectUntil and clock < item.rejectUntil then
			b.BackgroundColor3 = Color3.fromRGB(120, 30, 30)
		else
			b.BackgroundColor3 = item.def.color
		end
	end
	self:UpdateRing(now)

	-- выбор позиции: таймер
	if self.choice and self.choiceFrame.Visible then
		local rem = Config.Rules.ChoiceTimeout - (now - self.choice.t0)
		self.choiceTimer.Text = self.choice.mine and string.format("%.0f s (default: BOTTOM)", math.max(0, rem)) or ""
	end

	-- подсказка на ПК по позиции
	if self.hint then
		if state == "Neutral" then
			self.hint.Text = "WASD move · E hand fight (hold after parry = wrist) · J/K/L shots (hold = drive, tap again = fake) · SPACE sprawl · F block · V camera"
		elseif battle then
			self.hint.Text = "HOLD the HOLD buttons to push the bar · TAP buttons when it says NOW! · every move costs stamina"
		else
			self.hint.Text = "V camera · RMB look"
		end
	end
end

------------------------------------------------------------------------------------------
-- Стик
------------------------------------------------------------------------------------------
function HUD:BuildStick()
	self.stickBase = frame(self.gui, {
		Name = "StickBase",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(140, 140),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.82,
		Visible = false,
	})
	corner(self.stickBase)
	stroke(self.stickBase, 2, WHITE, 0.5)
	self.stickKnob = frame(self.gui, {
		Name = "StickKnob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(60, 60),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.35,
		Visible = false,
	})
	corner(self.stickKnob)
end

function HUD:ShowStick(origin, knob, radius)
	self.stickBase.Size = UDim2.fromOffset(radius * 2, radius * 2)
	self.stickBase.Position = UDim2.fromOffset(origin.X, origin.Y)
	self.stickKnob.Position = UDim2.fromOffset(knob.X, knob.Y)
	self.stickBase.Visible = true
	self.stickKnob.Visible = true
end

function HUD:HideStick()
	self.stickBase.Visible = false
	self.stickKnob.Visible = false
end

return HUD
