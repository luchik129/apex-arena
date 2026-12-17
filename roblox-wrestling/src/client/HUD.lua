--!nonstrict
-- Интерфейс: табло, полоска контроля рук, всплывающие надписи, затемнение,
-- кнопки для телефона, стик, переключатель камеры и уровня бота.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local HUD = {}
HUD.__index = HUD

local FONT = Enum.Font.GothamBlack
local FONT2 = Enum.Font.GothamBold

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = r or UDim.new(1, 0)
	c.Parent = obj
	return c
end

local function stroke(obj, th, col, tr)
	local s = Instance.new("UIStroke")
	s.Thickness = th or 2
	s.Color = col or Color3.new(0, 0, 0)
	s.Transparency = tr or 0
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
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextScaled = true
	for k, v in pairs(props) do
		t[k] = v
	end
	t.Parent = parent
	return t
end

-- Раскладка кнопок для телефона: центр (в «юнитах» от правого нижнего угла), размер в юнитах.
-- Юнит = 12% высоты экрана (но не больше 90px). Меняй тут, если неудобно.
HUD.Layout = {
	{ action = "Sprawl", label = "SPRAWL", x = 1.0, y = 1.0, size = 1.35, color = Color3.fromRGB(40, 110, 220) },
	{ action = "Downblock", label = "DOWN\nBLOCK", x = 2.55, y = 0.72, size = 1.05, color = Color3.fromRGB(40, 150, 200) },
	{ action = "DoubleLeg", label = "DOUBLE", x = 2.3, y = 2.12, size = 1.05, color = Color3.fromRGB(205, 50, 50) },
	{ action = "SingleLeg", label = "SINGLE", x = 1.0, y = 2.6, size = 1.0, color = Color3.fromRGB(225, 110, 40) },
	{ action = "HighCrotch", label = "HIGH C", x = 3.5, y = 1.75, size = 0.95, color = Color3.fromRGB(190, 60, 120) },
	{ action = "Hand", label = "HAND", x = 3.9, y = 0.65, size = 1.1, color = Color3.fromRGB(60, 160, 90) },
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
	self.actionHandlers = {}
	self:BuildScoreboard()
	self:BuildFeedback()
	self:BuildButtons()
	self:BuildStick()
	return self
end

function HUD:OnButton(fn)
	table.insert(self.actionHandlers, fn)
end

------------------------------------------------------------------------------------------
function HUD:BuildScoreboard()
	local sb = frame(self.gui, {
		Name = "Scoreboard",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(380, 58),
		BackgroundColor3 = Color3.fromRGB(16, 16, 20),
		BackgroundTransparency = 0.15,
	})
	corner(sb, UDim.new(0, 10))
	local function side(x, col, align)
		local f = frame(sb, {
			Position = UDim2.new(x, x == 0 and 4 or -4, 0, 4),
			AnchorPoint = Vector2.new(x, 0),
			Size = UDim2.new(0.5, -6, 1, -8),
			BackgroundColor3 = col,
		})
		corner(f, UDim.new(0, 8))
		local name = text(f, {
			Size = UDim2.new(0.68, -8, 0.5, 0),
			Position = UDim2.new(align == "L" and 0 or 0.32, 6, 0.08, 0),
			Font = FONT2,
			TextXAlignment = align == "L" and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
			Text = "",
		})
		local score = text(f, {
			Size = UDim2.new(0.3, 0, 0.9, 0),
			Position = UDim2.new(align == "L" and 0.7 or 0, 0, 0.05, 0),
			Text = "0",
		})
		local tag = text(f, {
			Size = UDim2.new(0.6, -8, 0.32, 0),
			Position = UDim2.new(align == "L" and 0 or 0.4, 6, 0.6, 0),
			Font = FONT2,
			TextTransparency = 0.25,
			TextXAlignment = align == "L" and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
			Text = "",
		})
		return name, score, tag
	end
	self.nameA, self.scoreA, self.tagA = side(0, Config.Colors.SingletA, "L")
	self.nameB, self.scoreB, self.tagB = side(1, Config.Colors.SingletB, "R")

	-- полоска «контроль рук»
	local bar = frame(self.gui, {
		Name = "AdvBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 72),
		Size = UDim2.fromOffset(300, 10),
		BackgroundColor3 = Color3.fromRGB(30, 30, 36),
		BackgroundTransparency = 0.2,
	})
	corner(bar)
	self.advFill = frame(bar, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Config.Colors.SingletA,
	})
	corner(self.advFill)
	frame(bar, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 2, 1, 6), BackgroundColor3 = Color3.new(1, 1, 1) })
	text(self.gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 84),
		Size = UDim2.fromOffset(200, 12),
		Font = FONT2,
		TextTransparency = 0.35,
		Text = "HAND CONTROL",
	})

	-- кнопки камеры и уровня бота
	local function smallButton(name, pos, label)
		local b = Instance.new("TextButton")
		b.Name = name
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = pos
		b.Size = UDim2.fromOffset(104, 34)
		b.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
		b.BackgroundTransparency = 0.2
		b.Font = FONT2
		b.TextScaled = true
		b.TextColor3 = Color3.new(1, 1, 1)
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
	self.camButton = smallButton("Cam", UDim2.new(1, -12, 0, 12), "CAM: 3RD")
	self.botButton = smallButton("Bot", UDim2.new(1, -12, 0, 52), "BOT: MED")

	if not UserInputService.TouchEnabled or UserInputService.KeyboardEnabled then
		text(self.gui, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 12, 1, -10),
			Size = UDim2.fromOffset(640, 18),
			Font = FONT2,
			TextScaled = true,
			TextTransparency = 0.25,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "WASD move · E hand fight · J single · K double · L high crotch · SPACE sprawl · F downblock · V camera · RMB look",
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
		self.nameA.Text = folder:GetAttribute("NameA") or ""
		self.nameB.Text = folder:GetAttribute("NameB") or ""
		self.scoreA.Text = tostring(folder:GetAttribute("ScoreA") or 0)
		self.scoreB.Text = tostring(folder:GetAttribute("ScoreB") or 0)
		self.tagA.Text = (myCorner == "A") and "YOU · RED ANKLET" or "RED ANKLET"
		self.tagB.Text = (myCorner == "B") and "YOU · GREEN ANKLET" or "GREEN ANKLET"
		local lvl = folder:GetAttribute("BotLevel") or 2
		self.botButton.Text = "BOT: " .. (BOT_NAMES[lvl] or "MED")
		self.botButton.Visible = folder:GetAttribute("HasBot") == true
		local adv = (folder:GetAttribute("Adv") or 0) / 100
		local w = math.abs(adv) * 0.5
		self.advFill.Size = UDim2.fromScale(w, 1)
		self.advFill.Position = UDim2.fromScale(adv >= 0 and 0.5 - w or 0.5, 0.5)
		self.advFill.BackgroundColor3 = adv >= 0 and Config.Colors.SingletA or Config.Colors.SingletB
	end
	table.insert(self.matchConn, folder.AttributeChanged:Connect(refresh))
	refresh()
end

------------------------------------------------------------------------------------------
function HUD:BuildFeedback()
	self.big = text(self.gui, {
		Name = "Big",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromScale(0.6, 0.1),
		Text = "",
		TextTransparency = 1,
		ZIndex = 5,
	})
	stroke(self.big, 3, Color3.new(0, 0, 0), 0.2)
	self.small = text(self.gui, {
		Name = "Small",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromScale(0.3, 0.05),
		Text = "",
		TextTransparency = 1,
		ZIndex = 5,
	})
	stroke(self.small, 2, Color3.new(0, 0, 0), 0.3)
	self.fade = frame(self.gui, {
		Name = "Fade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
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
	label.TextColor3 = color or Color3.new(1, 1, 1)
	label.TextTransparency = 0
	local s = label:FindFirstChildOfClass("UIStroke")
	if s then
		s.Transparency = 0.2
	end
	label.Size = UDim2.new(base.X.Scale * 1.3, 0, base.Y.Scale * 1.3, 0)
	TweenService:Create(label, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = base }):Play()
	self.popToken = (self.popToken or 0) + 1
	local myTok = self.popToken
	label:SetAttribute("Token", myTok)
	task.delay(dur or 1.1, function()
		if label:GetAttribute("Token") == myTok then
			TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			if s then
				TweenService:Create(s, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			end
		end
	end)
end

local KIND_COLORS = {
	score = Color3.fromRGB(255, 215, 70),
	def = Color3.fromRGB(110, 190, 255),
	shot = Color3.fromRGB(255, 120, 90),
	hand = Color3.fromRGB(140, 235, 150),
	miss = Color3.fromRGB(200, 200, 200),
	info = Color3.fromRGB(255, 255, 255),
	timing = Color3.fromRGB(255, 170, 60),
}

function HUD:OnEvent(ev)
	local char = self.player.Character
	if not char or char:GetAttribute("MatchId") ~= ev.m then
		return
	end
	if ev.type == "Fx" then
		if ev.kind == "timing" then
			if ev.w == char then
				self:Pop(self.small, ev.text, KIND_COLORS.timing, 0.9)
			end
		elseif ev.kind == "hand" then
			self:Pop(self.small, ev.text, KIND_COLORS.hand, 0.7)
		else
			self:Pop(self.big, ev.text, KIND_COLORS[ev.kind] or Color3.new(1, 1, 1), 1.2)
		end
	elseif ev.type == "Reset" then
		TweenService:Create(self.fade, TweenInfo.new(0.35), { BackgroundTransparency = 0.05 }):Play()
	elseif ev.type == "Neutral" then
		TweenService:Create(self.fade, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
	end
end

------------------------------------------------------------------------------------------
function HUD:BuildButtons()
	local holder = frame(self.gui, {
		Name = "TouchButtons",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = UserInputService.TouchEnabled,
	})
	self.buttonHolder = holder
	self.buttons = {}
	for _, def in ipairs(HUD.Layout) do
		local b = Instance.new("TextButton")
		b.Name = def.action
		b.AnchorPoint = Vector2.new(0.5, 0.5)
		b.BackgroundColor3 = def.color
		b.BackgroundTransparency = 0.15
		b.AutoButtonColor = false
		b.Font = FONT
		b.Text = def.label
		b.TextScaled = true
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Parent = holder
		corner(b)
		stroke(b, 2, Color3.new(1, 1, 1), 0.55)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.16, 0)
		pad.PaddingRight = UDim.new(0.16, 0)
		pad.PaddingTop = UDim.new(0.28, 0)
		pad.PaddingBottom = UDim.new(0.28, 0)
		pad.Parent = b
		local function press()
			b.BackgroundTransparency = 0
			local s = b:FindFirstChildOfClass("UIStroke")
			if s then
				s.Transparency = 0
			end
			for _, f in ipairs(self.actionHandlers) do
				f(def.action)
			end
			task.delay(0.12, function()
				b.BackgroundTransparency = 0.15
				if s then
					s.Transparency = 0.55
				end
			end)
		end
		b.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
				press()
			end
		end)
		self.buttons[def.action] = { button = b, def = def }
	end
	local function layout()
		local cam = workspace.CurrentCamera
		local vs = cam and cam.ViewportSize or Vector2.new(1280, 720)
		local u = math.min(vs.Y * 0.12, 90)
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

function HUD:BuildStick()
	self.stickBase = frame(self.gui, {
		Name = "StickBase",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(140, 140),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.82,
		Visible = false,
	})
	corner(self.stickBase)
	stroke(self.stickBase, 2, Color3.new(1, 1, 1), 0.5)
	self.stickKnob = frame(self.gui, {
		Name = "StickKnob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(60, 60),
		BackgroundColor3 = Color3.new(1, 1, 1),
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
