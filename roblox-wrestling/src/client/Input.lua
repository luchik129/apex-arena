--!nonstrict
-- Ввод: клавиатура, геймпад, сенсор (свой плавающий стик слева + кнопки справа).
-- Наружу: GetMove() -> Vector2 (x вправо, y вперёд), OnSlot(fn(slot, down)), ConsumeLook() -> Vector2.
-- Кнопки — это «слоты» (S — вниз, A — движение, H — руки): что они делают, зависит от позиции (см. Context.lua).
-- Input.device: "kb" | "pad" | "touch" — последнее использованное устройство (для подписей кнопок).
-- Важно и нажатие, и отпускание: удержание продлевает действие.
local UserInputService = game:GetService("UserInputService")

local Input = {}
Input.__index = Input

Input.Keys = {
	-- клавиатура: всё под левой рукой, мышь не нужна
	[Enum.KeyCode.Space] = "S", -- ВНИЗ: проход / спроул / главный удерживаемый приём
	[Enum.KeyCode.Q] = "A", -- ДВИЖЕНИЕ: финт / смена / вторая техника
	[Enum.KeyCode.E] = "H", -- РУКИ: захват рук / контроль рук
	-- запасные (правая рука)
	[Enum.KeyCode.J] = "S",
	[Enum.KeyCode.K] = "A",
	[Enum.KeyCode.L] = "H",
	-- геймпад
	[Enum.KeyCode.ButtonA] = "S",
	[Enum.KeyCode.ButtonR2] = "S",
	[Enum.KeyCode.ButtonX] = "A",
	[Enum.KeyCode.ButtonL2] = "A",
	[Enum.KeyCode.ButtonY] = "H",
	[Enum.KeyCode.ButtonR1] = "H",
}

local MOVE = {
	[Enum.KeyCode.W] = Vector2.new(0, 1), [Enum.KeyCode.Up] = Vector2.new(0, 1),
	[Enum.KeyCode.S] = Vector2.new(0, -1), [Enum.KeyCode.Down] = Vector2.new(0, -1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0), [Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0), [Enum.KeyCode.Right] = Vector2.new(1, 0),
}

function Input.new(hud)
	local self = setmetatable({}, Input)
	self.hud = hud
	self.held = {}
	self.stickTouch = nil
	self.stickOrigin = nil
	self.stickVec = Vector2.zero
	self.pad = Vector2.zero
	self.look = Vector2.zero
	self.lookTouches = {}
	self.rmb = false
	self.listeners = {}
	self.camToggle = {}
	self.stickRadius = 70
	if hud then
		hud.input = self
	end
	self.device = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and "touch" or "kb"

	UserInputService.InputBegan:Connect(function(io, gp)
		if io.UserInputType == Enum.UserInputType.Keyboard or io.UserInputType.Name:sub(1, 7) == "Gamepad" then
			if gp and io.UserInputType == Enum.UserInputType.Keyboard then
				return -- печатает в чат
			end
			self.device = io.UserInputType == Enum.UserInputType.Keyboard and "kb" or "pad"
			if MOVE[io.KeyCode] then
				self.held[io.KeyCode] = true
			end
			-- бег в лобби: Shift держать, на геймпаде — нажать стик (L3), переключатель
			if io.KeyCode == Enum.KeyCode.LeftShift or io.KeyCode == Enum.KeyCode.RightShift then
				self.sprintKey = true
			elseif io.KeyCode == Enum.KeyCode.ButtonL3 then
				self.sprintToggle = not self.sprintToggle
			end
			local a = Input.Keys[io.KeyCode]
			if a then
				self:Fire(a, true)
			end
			if io.KeyCode == Enum.KeyCode.V or io.KeyCode == Enum.KeyCode.ButtonSelect then
				for _, f in ipairs(self.camToggle) do
					f()
				end
			end
		elseif io.UserInputType == Enum.UserInputType.MouseButton2 then
			self.rmb = true
		end
	end)
	UserInputService.InputEnded:Connect(function(io)
		local a = Input.Keys[io.KeyCode]
		if a then
			self:Fire(a, false)
		end
		if io.KeyCode == Enum.KeyCode.LeftShift or io.KeyCode == Enum.KeyCode.RightShift then
			self.sprintKey = false
		end
		if MOVE[io.KeyCode] then
			self.held[io.KeyCode] = nil
		elseif io.UserInputType == Enum.UserInputType.MouseButton2 then
			self.rmb = false
		end
	end)
	UserInputService.InputChanged:Connect(function(io, gp)
		if io.UserInputType == Enum.UserInputType.MouseMovement and self.rmb then
			self.look = self.look + Vector2.new(io.Delta.X, io.Delta.Y)
		elseif io.KeyCode == Enum.KeyCode.Thumbstick1 then
			local p = io.Position
			local v = Vector2.new(p.X, p.Y)
			self.pad = v.Magnitude > 0.18 and v or Vector2.zero
		elseif io.KeyCode == Enum.KeyCode.Thumbstick2 then
			local p = io.Position
			if math.abs(p.X) > 0.2 then
				self.look = self.look + Vector2.new(p.X * 12, 0)
			end
		end
	end)

	-- сенсор: левая часть экрана — плавающий стик, правая (мимо кнопок) — обзор
	UserInputService.TouchStarted:Connect(function(touch, gp)
		if gp then
			return
		end
		local cam = workspace.CurrentCamera
		local w = cam and cam.ViewportSize.X or 1000
		local p = touch.Position
		self.device = "touch"
		if p.X < w * 0.45 and not self.stickTouch then
			self.stickTouch = touch
			self.stickOrigin = Vector2.new(p.X, p.Y)
			self.stickVec = Vector2.zero
			if self.hud then
				self.hud:ShowStick(self.stickOrigin, self.stickOrigin, self.stickRadius)
			end
		elseif p.X >= w * 0.45 then
			self.lookTouches[touch] = Vector2.new(p.X, p.Y)
		end
	end)
	UserInputService.TouchMoved:Connect(function(touch)
		local p = Vector2.new(touch.Position.X, touch.Position.Y)
		if touch == self.stickTouch then
			local d = p - self.stickOrigin
			local r = self.stickRadius
			if d.Magnitude > r then
				-- стик «едет» за пальцем, если тянуть дальше радиуса
				self.stickOrigin = self.stickOrigin + d.Unit * (d.Magnitude - r)
				d = p - self.stickOrigin
			end
			local v = d / r
			if v.Magnitude < 0.12 then
				v = Vector2.zero
			end
			self.stickVec = Vector2.new(v.X, -v.Y)
			if self.hud then
				self.hud:ShowStick(self.stickOrigin, self.stickOrigin + d, r)
			end
		elseif self.lookTouches[touch] then
			local last = self.lookTouches[touch]
			self.look = self.look + (p - last)
			self.lookTouches[touch] = p
		end
	end)
	UserInputService.TouchEnded:Connect(function(touch)
		if touch == self.stickTouch then
			self.stickTouch = nil
			self.stickVec = Vector2.zero
			if self.hud then
				self.hud:HideStick()
			end
		end
		self.lookTouches[touch] = nil
	end)
	return self
end

function Input:OnSlot(fn)
	table.insert(self.listeners, fn)
end

function Input:OnCameraToggle(fn)
	table.insert(self.camToggle, fn)
end

function Input:Fire(slot, down)
	for _, f in ipairs(self.listeners) do
		f(slot, down)
	end
end

function Input:GetMove()
	local v = Vector2.zero
	for k in pairs(self.held) do
		v = v + MOVE[k]
	end
	if v.Magnitude > 1 then
		v = v.Unit
	end
	if self.stickVec.Magnitude > v.Magnitude then
		v = self.stickVec
	end
	if self.pad.Magnitude > v.Magnitude then
		v = self.pad
	end
	if v.Magnitude > 1 then
		v = v.Unit
	end
	return v
end

-- Бег в лобби. Тач: стик, оттянутый до края (стандартный стик Roblox сам даёт полную скорость).
function Input:Sprinting()
	if self.sprintKey then
		return true
	end
	if self.sprintToggle then
		if self.pad.Magnitude < 0.2 then
			self.sprintToggle = false -- отпустил стик — бег выключился
			return false
		end
		return true
	end
	return false
end

function Input:ConsumeLook()
	local l = self.look
	self.look = Vector2.zero
	return l
end

function Input:IsTouch()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

return Input
