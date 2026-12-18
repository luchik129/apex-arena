--!nonstrict
-- Интерфейс (минимум на экране, всё по ситуации).
--  * 3 кнопки: S (вниз: проход/спроул/держать), A (движение: финт/приём), H (руки). Пустые прячутся,
--    надпись = что произойдёт. На ПК — SPACE / Q / E под левой рукой, мышь не нужна.
--  * Карточка обучения (шаг k/n) и «тренер» — короткая строка «кто что сделал и почему».
--  * Одна шкала момента — появляется только в позиции и подписана целями именно этой позиции
--    («TAKEDOWN ◀ ▶ SPRAWL OUT»), на спине превращается в шкалу «лопатки к ковру».
--  * Одна строка-подсказка «что делать»: «HOLD DRIVE · TAP FINISH when green».
--  * Кольцо тайминга на D, когда соперник проходит; кольцо «окна» на кнопке приёма в позициях.
--  * Табло, выбор позиции, крупные надписи очков.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Moves = require(Shared:WaitForChild("Moves"))
local Net = require(Shared:WaitForChild("Net"))
local Context = require(Shared:WaitForChild("Context"))
local TutorialSteps = require(Shared:WaitForChild("TutorialSteps"))
local Slider = require(Shared:WaitForChild("Slider"))
local Lighting = game:GetService("Lighting")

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
	{ slot = "S", x = 1.05, y = 1.05, size = 1.5, color = Color3.fromRGB(46, 96, 170) },
	{ slot = "A", x = 2.45, y = 2.1, size = 1.25, color = Color3.fromRGB(176, 58, 46) },
	{ slot = "H", x = 2.95, y = 0.8, size = 1.05, color = Color3.fromRGB(58, 128, 84) },
}

-- Названия кнопок по устройству (подставляются в {S} {A} {H} {MOVE})
local KEYNAMES = {
	kb = { S = "SPACE", A = "Q", H = "E", MOVE = "WASD" },
	pad = { S = "(A)", A = "(X)", H = "(Y)", MOVE = "the LEFT STICK" },
	touch = { S = "DOWN", A = "MOVE", H = "HANDS", MOVE = "your LEFT THUMB" },
}

-- «Тренер»: почему так вышло. Позиции — что здесь главное (по 2 раза за сессию).
local COACH_POS = {
	["Leg/o"] = "YOU'VE GOT HIS LEG. HOLD {S} TO DRIVE — FILL THE BAR TO SCORE THE TAKEDOWN",
	["Leg/d"] = "HE HAS YOUR LEG! HOLD {S} TO SPRAWL YOUR HIPS BACK · {A} = WHIZZER",
	["Front/o"] = "YOU STUFFED HIS SHOT — HE'S UNDER YOU. HOLD {S} TO PRESSURE · {A} SPINS BEHIND (+3)",
	["Front/d"] = "YOUR SHOT GOT STUFFED. HOLD {S} TO LIFT YOUR HEAD · {A} RE-SHOOTS",
	["Mat/o"] = "YOU'RE ON TOP. HOLD {S} TO RIDE, BREAK HIM FLAT WITH {A}, THEN TURN HIM",
	["Mat/d"] = "YOU'RE ON BOTTOM. HOLD {S} TO KEEP BASE · {A} STAND UP · {H} SIT-OUT — ESCAPE = +1",
	["Exposure/o"] = "HIS BACK IS TO THE MAT! HOLD {S} TO SINK IT — 2 SEC = NEAR FALL, FLAT = PIN",
	["Exposure/d"] = "YOU'RE ON YOUR BACK! HOLD {S} TO BRIDGE · {A} = HIP HEIST OUT",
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
	self:BuildTutorial()
	self:BuildCoach()
	self:BuildStamina()
	return self
end

-- последнее устройство ввода: "kb" | "pad" | "touch"
function HUD:Device()
	if self.input and self.input.device then
		return self.input.device
	end
	return (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) and "touch" or "kb"
end

function HUD:Key(slot)
	return KEYNAMES[self:Device()][slot] or slot
end

-- подставить названия кнопок в текст
function HUD:Keyify(str)
	local names = KEYNAMES[self:Device()]
	return (string.gsub(str or "", "{(%u+)}", function(k)
		return names[k] or k
	end))
end

------------------------------------------------------------------------------------------
-- Обучение: карточка «шаг k/n» слева сверху, кнопка шага подсвечена
------------------------------------------------------------------------------------------
function HUD:BuildTutorial()
	local card = frame(self.gui, {
		Name = "Tutorial",
		Position = UDim2.new(0, 12, 0, 92),
		Size = UDim2.new(0.34, 0, 0, 118),
		BackgroundColor3 = Color3.fromRGB(18, 20, 26),
		BackgroundTransparency = 0.12,
		Visible = false,
	})
	corner(card, UDim.new(0, 10))
	stroke(card, 2, Color3.fromRGB(255, 214, 90), 0.2)
	local lim = Instance.new("UISizeConstraint")
	lim.MinSize = Vector2.new(250, 100)
	lim.MaxSize = Vector2.new(420, 140)
	lim.Parent = card
	self.tutStepText = text(card, {
		Position = UDim2.new(0, 12, 0, 8),
		Size = UDim2.new(0.5, 0, 0, 14),
		Font = FONT2,
		TextColor3 = Color3.fromRGB(255, 214, 90),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "TUTORIAL · 1/10",
	})
	self.tutTitle = text(card, {
		Position = UDim2.new(0, 12, 0, 24),
		Size = UDim2.new(1, -24, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	textStroke(self.tutTitle, 1.5, 0.5)
	self.tutBody = text(card, {
		Position = UDim2.new(0, 12, 0, 54),
		Size = UDim2.new(1, -24, 1, -62),
		Font = FONT2,
		TextScaled = true,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = Color3.fromRGB(230, 230, 230),
		Text = "",
	})
	local tl = Instance.new("UITextSizeConstraint")
	tl.MaxTextSize = 18
	tl.Parent = self.tutBody
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(1, 0)
	skip.Position = UDim2.new(1, -8, 0, 6)
	skip.Size = UDim2.fromOffset(64, 22)
	skip.BackgroundColor3 = Color3.fromRGB(60, 60, 68)
	skip.BackgroundTransparency = 0.2
	skip.Font = FONT2
	skip.TextScaled = true
	skip.TextColor3 = WHITE
	skip.Text = "SKIP"
	skip.Parent = card
	corner(skip, UDim.new(0, 6))
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = skip
	skip.Activated:Connect(function()
		InputRemote:FireServer("Tut", "skip")
	end)
	self.tutCard = card
	self.tutStep = 0
	self.tutShownStep = -1
end

function HUD:UpdateTutorial()
	local step = (self.folder and self.folder:GetAttribute("TutStep")) or 0
	self.tutStep = step
	local s = TutorialSteps[step]
	self.tutCard.Visible = s ~= nil
	self.tutButton.Visible = false -- обучение запускается из меню лобби
	self.tutSlot = s and s.slot or nil
	if s then
		self.tutStepText.Text = string.format("TUTORIAL · %d/%d", step, #TutorialSteps)
		self.tutTitle.Text = s.title
		-- текст обновляем каждый кадр: устройство могло смениться
		self.tutBody.Text = self:Keyify(s.text)
		if step ~= self.tutShownStep then
			self.tutShownStep = step
			-- новый шаг: короткий «пульс» карточки
			self.tutCard.BackgroundColor3 = Color3.fromRGB(70, 62, 30)
			TweenService:Create(self.tutCard, TweenInfo.new(0.5), { BackgroundColor3 = Color3.fromRGB(18, 20, 26) }):Play()
		end
	else
		self.tutShownStep = -1
	end
end

------------------------------------------------------------------------------------------
-- Тренер: одна строка по центру — «кто что сделал и почему» + что делать дальше
------------------------------------------------------------------------------------------
function HUD:BuildCoach()
	local holder = frame(self.gui, {
		Name = "Coach",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.71),
		Size = UDim2.new(0.62, 0, 0, 30),
		BackgroundColor3 = Color3.fromRGB(14, 14, 18),
		BackgroundTransparency = 0.3,
		Visible = false,
	})
	corner(holder, UDim.new(0, 8))
	local lim = Instance.new("UISizeConstraint")
	lim.MaxSize = Vector2.new(760, 30)
	lim.Parent = holder
	self.coachText = text(holder, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -16, 1, -8),
		Font = FONT2,
		Text = "",
	})
	self.coach = holder
	self.coachUntil = 0
	self.coachCount = {}
end

-- key — для лимита «сколько раз за сессию показывать» (limit = nil — всегда)
function HUD:Coach(key, msg, dur, limit, color)
	if not msg then
		return
	end
	if limit then
		local n = self.coachCount[key] or 0
		if n >= limit then
			return
		end
		self.coachCount[key] = n + 1
	end
	self.coachText.Text = self:Keyify(msg)
	self.coachText.TextColor3 = color or WHITE
	self.coach.Visible = true
	self.coachUntil = os.clock() + (dur or 2.5)
end

function HUD:SetVisuals(visuals, controller)
	self.visuals = visuals
	self.controller = controller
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
	self.tutButton = smallButton("Tutorial", UDim2.new(1, -12, 0, 86), "TUTORIAL")
	self.tutButton.Activated:Connect(function()
		InputRemote:FireServer("Tut", "start")
	end)

	self.isPC = UserInputService.KeyboardEnabled
	if self.isPC then
		self.hint = text(self.gui, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 12, 1, -10),
			Size = UDim2.fromOffset(560, 16),
			Font = FONT2,
			TextTransparency = 0.25,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "WASD move  ·  SPACE down: shoot / sprawl / hold  ·  Q move: fake / escape  ·  E hands  ·  V camera",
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
	-- маленькая полоска контроля рук (только в стойке, под табло)
	local bar = frame(self.gui, {
		Name = "AdvBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.fromOffset(200, 6),
		BackgroundColor3 = Color3.fromRGB(30, 30, 36),
		BackgroundTransparency = 0.35,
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
	self.gripText = text(self.gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 83),
		Size = UDim2.fromOffset(300, 13),
		Font = FONT2,
		TextTransparency = 0.2,
		Text = "",
	})
	textStroke(self.gripText, 1.2, 0.5)

	-- шкала момента: ниже центра экрана, рядом с борцами
	local holder = frame(self.gui, {
		Name = "Moment",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.83, 0),
		Size = UDim2.fromOffset(380, 112),
		BackgroundTransparency = 1,
		Visible = false,
	})
	self.moment = holder
	self.situation = text(holder, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(1, 0, 0, 20),
		Text = "",
	})
	textStroke(self.situation, 2, 0.3)
	local mb = frame(holder, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.new(1, 0, 0, 14),
		BackgroundColor3 = Color3.fromRGB(24, 24, 28),
		BackgroundTransparency = 0.25,
	})
	corner(mb)
	self.meterBar = mb
	self.meterStroke = stroke(mb, 2, WHITE, 0.7)
	self.mineFill = frame(mb, {
		Size = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = Color3.fromRGB(90, 190, 120),
	})
	corner(self.mineFill)
	-- отметки (для спины: 45° = ниар-фолл, край = туше)
	self.mark1 = frame(mb, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 1, 6), BackgroundColor3 = WHITE, BackgroundTransparency = 0.3 })
	self.mark2 = frame(mb, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.95, 0.5), Size = UDim2.new(0, 2, 1, 6), BackgroundColor3 = Color3.fromRGB(255, 210, 80), Visible = false })
	self.goalL = text(holder, {
		Position = UDim2.new(0, 0, 0, 40),
		Size = UDim2.new(0.5, -4, 0, 14),
		Font = FONT2,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(150, 235, 170),
		Text = "",
	})
	textStroke(self.goalL, 1.2, 0.4)
	self.goalR = text(holder, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 40),
		Size = UDim2.new(0.5, -4, 0, 14),
		Font = FONT2,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Color3.fromRGB(255, 150, 120),
		Text = "",
	})
	textStroke(self.goalR, 1.2, 0.4)

	-- ползунок тайминга: бегунок ходит туда-обратно; зелёная зона — твоя (золото = PERFECT),
	-- красная — его. Тапай приём, когда бегунок в зелёном.
	local track = frame(holder, {
		Name = "Slider",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 62),
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundColor3 = Color3.fromRGB(20, 20, 24),
		BackgroundTransparency = 0.2,
		ClipsDescendants = false,
	})
	corner(track, UDim.new(0, 6))
	self.slTrack = track
	self.slStroke = stroke(track, 2, WHITE, 0.7)
	self.slHis = frame(track, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.75, 0.5),
		Size = UDim2.fromScale(0.15, 0.7),
		BackgroundColor3 = Color3.fromRGB(196, 74, 64),
		BackgroundTransparency = 0.25,
	})
	corner(self.slHis, UDim.new(0, 4))
	self.slMine = frame(track, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.25, 0.5),
		Size = UDim2.fromScale(0.15, 0.86),
		BackgroundColor3 = Color3.fromRGB(70, 176, 104),
		BackgroundTransparency = 0.1,
	})
	corner(self.slMine, UDim.new(0, 4))
	self.slGold = frame(self.slMine, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.3, 1),
		BackgroundColor3 = Color3.fromRGB(236, 196, 72),
	})
	corner(self.slGold, UDim.new(0, 3))
	self.slNeedle = frame(track, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, 4, 1, 8),
		BackgroundColor3 = WHITE,
		ZIndex = 3,
	})
	stroke(self.slNeedle, 1, BLACK, 0.2)
	self.slArrow = text(self.slNeedle, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -1),
		Size = UDim2.fromOffset(14, 10),
		Font = FONT2,
		Text = "▶",
		TextTransparency = 0.3,
		ZIndex = 3,
	})
	self.slTag = text(holder, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, 60),
		Size = UDim2.fromOffset(120, 16),
		Text = "",
		Visible = false,
		ZIndex = 4,
	})
	textStroke(self.slTag, 2, 0.2)
	-- под полоской: какую клавишу держать (горит, когда давишь правильно) и почему зона такая
	self.slPush = text(holder, {
		Position = UDim2.new(0, 0, 0, 92),
		Size = UDim2.new(0.42, 0, 0, 16),
		Font = FONT2,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
		TextColor3 = Color3.fromRGB(190, 190, 196),
	})
	textStroke(self.slPush, 1.5, 0.3)
	self.slWhy = text(holder, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 92),
		Size = UDim2.new(0.58, 0, 0, 16),
		Font = FONT2,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	textStroke(self.slWhy, 1.5, 0.3)

	-- подсказка «что делать» (над кнопками, у правого края)
	self.prompt = text(self.gui, {
		Name = "Prompt",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -250),
		Size = UDim2.fromOffset(340, 18),
		Font = FONT2,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	textStroke(self.prompt, 1.5, 0.3)

	-- счёт ниар-фолла
	self.nf = text(self.gui, {
		Name = "NearFall",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.22),
		Size = UDim2.fromOffset(300, 48),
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
		self:CoachFx(ev, mine)
		local col = KIND_COLORS[ev.kind] or WHITE
		-- на экран — только то, что важно: очки, конец, тайминг своей защиты, финт, усталость
		if ev.kind == "timing" or ev.kind == "tired" then
			if mine then
				self:Pop(self.small, ev.text, col, 0.9)
			end
		elseif ev.kind == "fake" then
			if string.find(ev.text, "BIT") then
				self:Pop(self.small, ev.text, col, 0.9)
			end
		elseif ev.kind == "score" or ev.kind == "win" or ev.kind == "info" then
			self:Pop(self.big, ev.text, col, 1.4)
		end
	elseif ev.type == "Act" then
		if not mine and ev.w then
			local label = CALLOUT[ev.a]
			if Moves.Shots[ev.a] then
				self:Pop(self.callout, label, self:OppColor(), 0.8)
				self:StartRing(ev.a, ev.t0, ev.speed or 1, ev.ws)
				self:Coach("oppshot", "HE'S SHOOTING! PRESS {S} WHEN THE RING ON THE BUTTON TURNS GREEN", 1.6, 4, KIND_COLORS.shot)
			elseif ev.a == "Fake" then
				self:Pop(self.callout, "FAKE!", Color3.fromRGB(255, 230, 120), 0.6)
				self.ring = nil
				self:Coach("oppfake", "THAT WAS A FAKE — DON'T SPRAWL UNTIL HE REALLY DROPS", 1.6, 3, KIND_COLORS.fake)
			end
		end
	elseif ev.type == "Mv" then
		if mine and ev.q and ev.q ~= "free" then
			self:SliderFeedback(ev.q)
		end
		if not mine and ev.w and ev.ok ~= false then
			local label = CALLOUT[ev.a] or string.upper(ev.a)
			self:Pop(self.callout, label, self:OppColor(), 0.8)
		end
	elseif ev.type == "Reject" then
		local b = self.buttons[ev.slot]
		if b then
			b.rejectUntil = os.clock() + 0.3
		end
		if ev.why == "gassed" then
			self:Pop(self.small, "TOO TIRED", Color3.fromRGB(255, 140, 60), 0.6)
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

-- Отметка над бегунком после твоей попытки
function HUD:SliderFeedback(q)
	local tag = self.slTag
	if not tag then
		return
	end
	local col, txt = Color3.fromRGB(200, 200, 200), "MISS"
	if q == "perfect" then
		col, txt = Color3.fromRGB(255, 214, 90), "PERFECT"
	elseif q == "good" then
		col, txt = Color3.fromRGB(120, 235, 150), "GOOD"
	else
		self:Coach("slmiss", "MISS — TAP WHEN THE WHITE MARKER IS IN YOUR GREEN ZONE (GOLD = PERFECT)", 2.4, 3, KIND_COLORS.miss)
	end
	tag.Text = txt
	tag.TextColor3 = col
	tag.Visible = true
	tag.Position = UDim2.new(self.slNeedle.Position.X.Scale, 0, 0, 60)
	self.slTagUntil = os.clock() + 0.7
end

-- Объяснения к событиям сервера
function HUD:CoachFx(ev, mine)
	local t = ev.text or ""
	local inTut = (self.tutStep or 0) > 0
	if ev.kind == "timing" and mine then
		if t == "LATE" then
			self:Coach("late", "LATE — SPRAWL AS SOON AS HE DROPS LOW, NOT WHEN HE HITS YOU", 2.2, nil, KIND_COLORS.timing)
		elseif t == "EARLY" then
			self:Coach("early", "TOO EARLY — WAIT UNTIL HE COMMITS TO THE SHOT (RING GREEN)", 2.2, nil, KIND_COLORS.timing)
		end
	elseif t == "WHIFF" then
		if mine then
			self:Coach("whiff", "TOO FAR — WALK IN CLOSE (OR TIE UP WITH {H}) BEFORE YOU SHOOT", 2.4, nil, KIND_COLORS.miss)
		else
			self:Coach("hewhiff", "HE SHOT FROM TOO FAR AND MISSED — HE'S OPEN, ATTACK!", 2, 3, KIND_COLORS.chance)
		end
	elseif ev.kind == "def" and (t == "SPRAWL" or t == "DOWNBLOCK" or t == "PERFECT SPRAWL" or t == "PERFECT DOWNBLOCK") then
		if not mine and not inTut then
			self:Coach("stuffed", "HE SAW YOUR SHOT COMING. SET IT UP FIRST: TIE UP WITH {H} OR FAKE WITH {A}", 2.8, 4)
		end
	elseif ev.kind == "fake" and string.find(t, "BIT") then
		if mine then
			self:Coach("bit", "HE BIT ON THE FAKE — SHOOT NOW WITH {S}!", 1.6, nil, KIND_COLORS.chance)
		else
			self:Coach("ibit", "YOU BIT ON HIS FAKE — HE'S ABOUT TO SHOOT FOR REAL", 1.8, 3, KIND_COLORS.danger)
		end
	elseif ev.kind == "score" and not inTut then
		local why
		if string.find(t, "^TAKEDOWN") then
			why = mine and "+3 TAKEDOWN — YOU GOT BEHIND HIM WITH CONTROL. NOW RIDE HIM ON TOP"
				or "HE TOOK YOU DOWN (+3). KEEP YOUR BASE AND ESCAPE FOR +1"
		elseif string.find(t, "^ESCAPE") then
			why = mine and "+1 ESCAPE — YOU GOT AWAY FROM BOTTOM. BACK ON YOUR FEET"
				or "HE ESCAPED (+1). YOU'RE BACK IN NEUTRAL"
		elseif string.find(t, "^REVERSAL") then
			why = mine and "+2 REVERSAL — YOU WENT FROM BOTTOM TO TOP" or "HE REVERSED YOU (+2) — NOW YOU'RE ON BOTTOM"
		elseif string.find(t, "^NEAR FALL") then
			why = mine and "BACK POINTS! KEEP HIM THERE — SHOULDERS FLAT = PIN, YOU WIN"
				or "HE SCORED BACK POINTS — BRIDGE AND TURN TO YOUR BELLY"
		end
		if why then
			self:Coach("score" .. t .. tostring(mine), why, 3, 2, mine and KIND_COLORS.score or nil)
		end
	elseif t == "GASSED" and mine then
		self:Coach("gassed", "OUT OF GAS — EVERY MOVE COSTS STAMINA. EASE OFF FOR A SECOND", 2.5, 3, KIND_COLORS.tired)
	elseif string.find(t, "^STALLING") and mine then
		self:Coach("stall", "STALLING — THE REF WANTS YOU TO ATTACK, NOT BACK AWAY", 2.5, 3, KIND_COLORS.danger)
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
		if self.prompt then
			self.prompt.Position = UDim2.new(1, -14, 1, -(2.95 * u + 14))
		end
	end
	layout()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	end
end

-- Кольцо тайминга: сжимается к моменту, когда нужно нажать лучшую защиту
function HUD:StartRing(shotName, t0, speed, ws)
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
	-- окно сужается (хендфайт, финт, твоя усталость) — кольцо показывает реальное окно
	ws = math.clamp(ws or 1, 0.2, 1.2)
	local early = win.late + (win.early - win.late) * ws
	self.ring = {
		slot = "S",
		t0 = t0,
		contact = contact,
		gFrom = contact - early,
		gTo = contact - win.late,
		pFrom = contact - math.min(win.perfect[2], early),
		pTo = contact - win.perfect[1],
		name = best,
		tight = ws < 0.8,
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
		self.ringStroke.Color = Color3.fromRGB(255, 220, 90) -- PERFECT
		self.ringStroke.Thickness = 7
	elseif now >= r.gFrom and now <= r.gTo then
		self.ringStroke.Color = Color3.fromRGB(90, 235, 120) -- успеваешь
		self.ringStroke.Thickness = 5
	elseif now > r.gTo then
		self.ringStroke.Color = Color3.fromRGB(255, 90, 90)
		self.ringStroke.Thickness = 4
	else
		-- узкое окно (он выиграл руки / после финта / ты устал) — кольцо оранжевое
		self.ringStroke.Color = r.tight and Color3.fromRGB(255, 170, 80) or WHITE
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
-- Полоска тайминга живая: её длина = твой контроль. Свежий, давишь правильно, ведёшь —
-- полоска длиннее (и зона в пикселях крупнее); устал — короче и подрагивает.
------------------------------------------------------------------------------------------
function HUD:SliderLength(state, role, mw, char, dt)
	local base = (Config.Slider.Width[state] or Config.Slider.Width.Leg)[role] or 0.15
	local k = math.clamp(mw / base, 0.4, 1.6)
	local target = math.clamp(0.5 + 0.38 * k, 0.6, 1.08)
	self.slLen = self.slLen and (self.slLen + (target - self.slLen) * math.min(1, dt * 6)) or target
	local stam = char and (char:GetAttribute("Stamina") or 100) or 100
	local jitter = 0
	if stam < Config.Stamina.Tired then
		local amp = (1 - stam / Config.Stamina.Tired) * 2.5
		jitter = math.sin(os.clock() * 31) * amp
	end
	self.slTrack.Size = UDim2.new(self.slLen, 0, 0, 22)
	self.slTrack.Position = UDim2.new(0.5, jitter, 0, 62)
end

local PUSH_KEYS = {
	kb = { F = "HOLD W ▲", B = "HOLD S ▼", S = "HOLD A / D ◀▶" },
	pad = { F = "STICK ▲", B = "STICK ▼", S = "STICK ◀▶" },
	touch = { F = "THUMB ▲", B = "THUMB ▼", S = "THUMB ◀▶" },
}

function HUD:SliderHints(f, state, role)
	local pref = Config.Push[state] and Config.Push[state][role]
	if pref and self.input then
		local mv = self.input:GetMove()
		local a = (pref == "F" and mv.Y) or (pref == "B" and -mv.Y) or math.abs(mv.X)
		local on = a >= Config.Push.HoldAt
		self.slPush.Text = (PUSH_KEYS[self:Device()] or PUSH_KEYS.kb)[pref] .. (on and "  ✓" or "")
		self.slPush.TextColor3 = on and Color3.fromRGB(130, 240, 160) or Color3.fromRGB(190, 190, 196)
	else
		self.slPush.Text = ""
	end
	local why = f:GetAttribute((role == "o") and "SlWhyO" or "SlWhyD") or ""
	local out = {}
	for item in string.gmatch(why, "[^,]+") do
		local sign, label = item:sub(1, 1), item:sub(2)
		local col = (sign == "+") and "#82F0A0" or "#FF8A78"
		table.insert(out, string.format('<font color="%s">%s %s</font>', col, (sign == "+") and "▲" or "▼", label))
	end
	self.slWhy.Text = table.concat(out, "   ")
end

------------------------------------------------------------------------------------------
-- Выносливость: своя полоса внизу по центру, подписи «устал / выдохся», дыхание по краям
-- экрана и обесцвечивание картинки, когда сил мало
------------------------------------------------------------------------------------------
function HUD:BuildStamina()
	local h = frame(self.gui, {
		Name = "Stamina",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.fromOffset(300, 38),
		BackgroundTransparency = 1,
		Visible = false,
	})
	self.stam = h
	self.stamStatus = text(h, {
		Size = UDim2.new(1, 0, 0, 15),
		Font = FONT2,
		Text = "",
	})
	textStroke(self.stamStatus, 1.5, 0.3)
	local bg = frame(h, {
		Position = UDim2.new(0, 0, 0, 19),
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundColor3 = Color3.fromRGB(24, 24, 28),
		BackgroundTransparency = 0.2,
	})
	corner(bg)
	self.stamBg = bg
	self.stamStroke = stroke(bg, 2, WHITE, 0.75)
	self.stamFill = frame(bg, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(110, 200, 120),
	})
	corner(self.stamFill)
	-- отметка «устал»
	frame(bg, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(Config.Stamina.Tired / Config.Stamina.Max, 0.5),
		Size = UDim2.new(0, 2, 1, 4),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.5,
		ZIndex = 2,
	})
	self.stamLabel = text(bg, {
		Size = UDim2.fromScale(1, 1),
		Font = FONT2,
		Text = "STAMINA",
		TextTransparency = 0.15,
		ZIndex = 3,
	})
	textStroke(self.stamLabel, 1.2, 0.4)
	-- края экрана: темнеют и «дышат», когда сил мало
	self.vig = {}
	local sides = {
		{ UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 0.18, 0), 90 },
		{ UDim2.new(0, 0, 0.82, 0), UDim2.new(1, 0, 0.18, 0), -90 },
		{ UDim2.new(0, 0, 0, 0), UDim2.new(0.14, 0, 1, 0), 0 },
		{ UDim2.new(0.86, 0, 0, 0), UDim2.new(0.14, 0, 1, 0), 180 },
	}
	for _, sd in ipairs(sides) do
		local v = frame(self.gui, {
			Name = "Fatigue",
			Position = sd[1],
			Size = sd[2],
			BackgroundColor3 = Color3.fromRGB(60, 8, 8),
			BackgroundTransparency = 1,
			ZIndex = 0,
			Active = false,
		})
		local g = Instance.new("UIGradient")
		g.Rotation = sd[3]
		g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		g.Parent = v
		table.insert(self.vig, v)
	end
end

function HUD:UpdateStamina(char, show, dt)
	self.stam.Visible = show
	local S = Config.Stamina
	local s = (show and char) and (char:GetAttribute("Stamina") or S.Max) or S.Max
	local exhausted = show and char and char:GetAttribute("Exhausted") == true
	local frac = math.clamp(s / S.Max, 0, 1)
	self.stamShown = self.stamShown and (self.stamShown + (frac - self.stamShown) * math.min(1, dt * 8)) or frac
	local rising = frac > (self.stamPrev or frac) + 1e-4
	self.stamPrev = frac
	local t = os.clock()
	local level = 0 -- 0 — норма, 1 — устал, 2 — выдохся
	if show then
		self.stamFill.Size = UDim2.fromScale(self.stamShown, 1)
		local col
		if exhausted or s < S.Gassed then
			level = 2
			col = Color3.fromRGB(235, 70, 60)
			self.stamStatus.Text = exhausted and "EXHAUSTED — STOP AND BREATHE" or "GASSED — NO SHOTS"
			self.stamStatus.TextColor3 = Color3.fromRGB(255, 120, 100)
		elseif s < S.Tired then
			level = 1
			col = Color3.fromRGB(240, 170, 60)
			self.stamStatus.Text = rising and "TIRED — RECOVERING ▲" or "TIRED — EASE OFF"
			self.stamStatus.TextColor3 = Color3.fromRGB(255, 200, 120)
		else
			col = Color3.fromRGB(110, 200, 120)
			self.stamStatus.Text = (rising and frac < 0.98) and "RECOVERING ▲" or ""
			self.stamStatus.TextColor3 = Color3.fromRGB(190, 230, 200)
		end
		self.stamFill.BackgroundColor3 = col
		local pulse = (level > 0) and (0.5 + 0.5 * math.sin(t * (level == 2 and 9 or 5))) or 0
		self.stamStroke.Color = (level > 0) and col or WHITE
		self.stamStroke.Transparency = (level > 0) and (0.6 - 0.5 * pulse) or 0.75
		self.stamLabel.Text = string.format("STAMINA  %d", math.floor(s + 0.5))
	end
	-- дыхание по краям экрана (чем меньше сил, тем сильнее и чаще)
	local tiredK = show and math.clamp(1 - s / S.Tired, 0, 1) or 0
	if exhausted then
		tiredK = 1
	end
	local breath = 0.5 + 0.5 * math.sin(t * (2.2 + 2.5 * tiredK))
	local alpha = tiredK * (0.35 + 0.25 * breath)
	for _, v in ipairs(self.vig) do
		v.BackgroundTransparency = 1 - alpha
	end
	-- картинка слегка обесцвечивается (Lighting/Fatigue из default.project.json)
	local fx = Lighting:FindFirstChild("Fatigue")
	if fx then
		fx.Enabled = tiredK > 0.01
		fx.Saturation = -0.45 * tiredK
		fx.Contrast = 0.08 * tiredK
	end
end

------------------------------------------------------------------------------------------
-- Каждый кадр
------------------------------------------------------------------------------------------
function HUD:Update(dt)
	local f = self.folder
	local char, opp = self:MyModels()
	local wrestling = f ~= nil and char ~= nil and char:GetAttribute("Wrestler") == true
	self.buttonHolder.Visible = wrestling
	-- маленькие кнопки: камера — в матче, уровень бота — только в тренировке с ботом
	self.camButton.Visible = wrestling
	self.botButton.Visible = wrestling and f:GetAttribute("Mode") == "bot"
	self:UpdateTutorial()
	if self.coach.Visible and os.clock() > self.coachUntil then
		self.coach.Visible = false
	end
	-- тренер не должен закрывать шкалу момента
	self.coach.Position = self.moment.Visible and UDim2.new(0.5, 0, 0.83, -132) or UDim2.fromScale(0.5, 0.71)
	self.scoreboard.Visible = f ~= nil
	self:UpdateStamina(char, wrestling, dt)
	if not wrestling then
		self.moment.Visible = false
		self.advBar.Visible = false
		self.gripText.Visible = false
		self.prompt.Text = ""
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
	stam((self.myCorner == "A") and char or opp, self.sideA)
	stam((self.myCorner == "B") and char or opp, self.sideB)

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
	local info = {
		sub = (sub ~= "" and sub) or nil,
		kind = (kind ~= "" and kind) or nil,
		cradle = now < (f:GetAttribute("CradleUntil") or 0),
	}
	if state == "Neutral" then
		info.grip = char:GetAttribute("Grip") or ""
		info.oppGrip = opp and (opp:GetAttribute("Grip") or "") or ""
		if opp and self.visuals then
			local name, t = self.visuals:TrackName(opp)
			info.oppReaching = (name == "Reach" and t <= Config.Hands.ParryTo)
			info.oppSnapping = (name == "Snap" and t <= Config.Hands.SnapTime)
			if name and Moves.Shots[name] then
				info.oppShot = name
			end
		end
		info.shot = self.controller and self.controller:PredictShot() or "DoubleLeg"
	end
	local ctx = Context.Get(state, role, info)

	-- тренер: вход в новую позицию — что здесь главное
	local posKey = role and (state .. "/" .. role) or state
	if posKey ~= self.lastPosKey then
		self.lastPosKey = posKey
		if (self.tutStep or 0) == 0 and COACH_POS[posKey] then
			self:Coach(posKey, COACH_POS[posKey], 3.2, 2, (role == "o") and Color3.fromRGB(170, 240, 190) or Color3.fromRGB(255, 200, 150))
		end
	end

	-- стойка: только маленький контроль рук и хваты
	local neutral = (state == "Neutral")
	local adv = (f:GetAttribute("Adv") or 0)
	local gripMine = info.grip and info.grip ~= ""
	local gripHis = info.oppGrip and info.oppGrip ~= ""
	self.advBar.Visible = neutral and (math.abs(adv) > 4 or gripMine or gripHis)
	self.gripText.Visible = self.advBar.Visible
	if neutral then
		local parts = {}
		if gripMine then
			table.insert(parts, "YOU: " .. string.upper(info.grip))
		end
		if gripHis then
			table.insert(parts, "HE: " .. string.upper(info.oppGrip))
		end
		self.gripText.Text = table.concat(parts, "  ·  ")
	end

	-- шкала момента
	local battle = (state == "Leg" or state == "Front" or state == "Mat" or state == "Exposure") and role ~= nil
	self.moment.Visible = battle
	local myOpening, hisOpening = false, false
	if battle then
		local m = f:GetAttribute("Meter") or 0.5
		self.mShown = self.mShown and (self.mShown + (m - self.mShown) * math.min(1, dt * 10)) or m
		local mine = (role == "o") and self.mShown or (1 - self.mShown)
		local gl, gr = Context.MeterGoals(state, role, info)
		self.situation.Text = Context.Banner(state, role, info)
		self.situation.TextColor3 = (role == "o") and Color3.fromRGB(170, 240, 190) or Color3.fromRGB(255, 200, 150)
		self.goalL.Text = "◀ " .. (gl or "")
		self.goalR.Text = (gr or "") .. " ▶"
		self.mineFill.Size = UDim2.fromScale(math.clamp(mine, 0, 1), 1)
		local good = mine >= 0.5
		self.mineFill.BackgroundColor3 = good and Color3.fromRGB(90, 190, 120) or Color3.fromRGB(220, 120, 70)
		if state == "Exposure" then
			-- шкала «лопатки к ковру»: отметка ниар-фолла и туше
			local E = Config.Battle.Exposure
			local crit = (role == "o") and E.Criteria or (1 - E.Criteria)
			local pin = (role == "o") and E.Pinned or (1 - E.Pinned)
			self.mark1.Position = UDim2.fromScale(crit, 0.5)
			self.mark2.Position = UDim2.fromScale(pin, 0.5)
			self.mark2.Visible = true
		else
			self.mark1.Position = UDim2.fromScale(0.5, 0.5)
			self.mark2.Visible = false
		end
		-- ползунок тайминга
		local spec = Slider.FromFolder(f, now)
		self.slTrack.Visible = spec ~= nil
		self.slPush.Visible = spec ~= nil
		self.slWhy.Visible = spec ~= nil
		if spec then
			local his = (role == "o") and "d" or "o"
			local mc, mw, mp = spec[role .. "c"], spec[role .. "w"], spec[role .. "p"]
			self:SliderLength(state, role, mw, char, dt)
			self:SliderHints(f, state, role)
			local hc, hw = spec[his .. "c"], spec[his .. "w"]
			self.slMine.Position = UDim2.fromScale(mc, 0.5)
			self.slMine.Size = UDim2.fromScale(mw, 0.86)
			self.slGold.Size = UDim2.fromScale(math.clamp(mp / math.max(mw, 0.01), 0, 1), 1)
			self.slHis.Position = UDim2.fromScale(hc, 0.5)
			self.slHis.Size = UDim2.fromScale(hw, 0.7)
			local x = Slider.Pos(spec, now)
			self.slNeedle.Position = UDim2.fromScale(x, 0.5)
			self.slArrow.Text = (Slider.Dir(spec, now) > 0) and "▶" or "◀"
			local q = Slider.Hit(spec, now, role)
			myOpening = q ~= nil
			hisOpening = Slider.Hit(spec, now, his) ~= nil
			self.slNeedle.BackgroundColor3 = (q == "perfect") and Color3.fromRGB(255, 220, 100) or WHITE
			if myOpening then
				self.slStroke.Color = Color3.fromRGB(120, 255, 160)
				self.slStroke.Transparency = 0
			elseif hisOpening then
				self.slStroke.Color = Color3.fromRGB(255, 110, 100)
				self.slStroke.Transparency = 0.2
			else
				self.slStroke.Color = WHITE
				self.slStroke.Transparency = 0.7
			end
		end
		if self.slTagUntil and os.clock() > self.slTagUntil then
			self.slTag.Visible = false
			self.slTagUntil = nil
		end
		if myOpening then
			self.meterStroke.Color = Color3.fromRGB(120, 255, 160)
			self.meterStroke.Transparency = 0
		elseif hisOpening then
			self.meterStroke.Color = Color3.fromRGB(255, 110, 100)
			self.meterStroke.Transparency = 0.2
		else
			self.meterStroke.Color = WHITE
			self.meterStroke.Transparency = 0.75
		end
	end

	-- ниар-фолл
	local nfT0 = f:GetAttribute("NfT0") or 0
	if state == "Exposure" and nfT0 > 0 then
		self.nf.Visible = true
		self.nf.Text = "NEAR FALL · " .. tostring(math.max(1, math.floor(now - nfT0)))
	else
		self.nf.Visible = false
	end

	-- кнопки
	local clock = os.clock()
	local promptParts = {}
	for _, slot in ipairs(Context.Slots) do
		local item = self.buttons[slot]
		local e = Context.Button(ctx, slot)
		local b = item.button
		local heldAt = self.heldSlots[slot]
		b.Visible = e ~= nil
		if e then
			item.label.Text = e.l or ""
			local dev = self:Device()
			item.key.Text = (dev == "kb") and ("[" .. KEYNAMES.kb[slot] .. "]") or KEYNAMES[dev][slot]
			local both = (e.hold ~= nil and e.a ~= nil)
			item.holdTag.Visible = e.hold ~= nil
			item.holdTag.Text = both and (e.tap and ("TAP: " .. e.tap) or "TAP · HOLD") or "HOLD"
			b.BackgroundTransparency = heldAt and 0.02 or 0.2
			local tapMove = battle and e.a ~= nil and slot ~= "S"
			local openTap = tapMove and myOpening
			item.now.Visible = openTap
			local tutGlow = (self.tutSlot == slot)
			if tutGlow and not heldAt then
				-- обучение: нужная кнопка мигает жёлтым
				item.stroke.Color = Color3.fromRGB(255, 214, 90)
				item.stroke.Transparency = 0
				item.stroke.Thickness = 4 + math.sin(clock * 8) * 2
			elseif heldAt then
				item.stroke.Color = WHITE
				item.stroke.Transparency = 0
				item.stroke.Thickness = 4
			elseif openTap then
				item.stroke.Color = Color3.fromRGB(120, 255, 160)
				item.stroke.Transparency = 0
				item.stroke.Thickness = 3 + math.sin(clock * 16) * 1.2
			else
				item.stroke.Color = WHITE
				item.stroke.Transparency = 0.6
				item.stroke.Thickness = 2
			end
			item.fill.Size = UDim2.fromScale(1, 0)
			-- подсказка
			if battle then
				local k = self:Key(slot)
				if e.hold then
					table.insert(promptParts, "HOLD " .. k .. " " .. (e.l or "") .. (e.tap and (" · TAP " .. e.tap) or ""))
				elseif e.a and slot == "A" then
					table.insert(promptParts, k .. " " .. (e.l or "") .. " ON GREEN")
				elseif e.a then
					table.insert(promptParts, k .. " " .. (e.l or ""))
				end
			end
		end
		if item.rejectUntil and clock < item.rejectUntil then
			b.BackgroundColor3 = Color3.fromRGB(110, 34, 30)
		else
			b.BackgroundColor3 = item.def.color
		end
	end
	if battle then
		self.prompt.Text = table.concat(promptParts, "  ·  ")
	elseif state == "Neutral" and self.ring then
		local e = Context.Button(ctx, "S")
		self.prompt.Text = self:Key("S") .. " = " .. ((e and e.l) or "SPRAWL") .. " WHEN THE RING IS GREEN"
	elseif state == "Neutral" then
		local sh = info.shot and Context.ShotShort[info.shot] or "DOUBLE"
		self.prompt.Text = self:Key("S") .. " SHOOT " .. sh .. "  ·  " .. self:Key("A") .. " FAKE  ·  " .. self:Key("H") .. " HANDS"
	else
		self.prompt.Text = ""
	end
	self:UpdateRing(now)

	-- выбор позиции: таймер
	if self.choice and self.choiceFrame.Visible then
		local rem = Config.Rules.ChoiceTimeout - (now - self.choice.t0)
		self.choiceTimer.Text = self.choice.mine and string.format("%.0f s (default: BOTTOM)", math.max(0, rem)) or ""
	end

	if self.hint then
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
