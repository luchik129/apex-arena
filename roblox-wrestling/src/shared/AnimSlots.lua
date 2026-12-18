--!nonstrict
-- Слоты под свои анимации (Blender / Animation Editor) — ReplicatedStorage/Animations:
--   Stance, HandFight, HighCrotch, SingleLeg, DoubleLeg, Sprawl, Downblock.
-- Каждый слот — объект Animation. Пока AnimationId пустой, работает встроенная процедурная поза
-- (IK к сопернику и ковру). Вставь id загруженной анимации (rbxassetid://...) — и в этой ситуации
-- телом будет управлять Animator. Атрибуты Animation: Loop (зациклить), Speed (скорость).
-- Чтобы id не потерялся при пересборке места, впиши его и в default.project.json (см. CLAUDE.md).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimSlots = {}

AnimSlots.Slots = { "Stance", "HandFight", "HighCrotch", "SingleLeg", "DoubleLeg", "Sprawl", "Downblock" }

-- клип процедурной анимации -> слот
AnimSlots.FromClip = {
	HighCrotch = "HighCrotch",
	SingleLeg = "SingleLeg",
	DoubleLeg = "DoubleLeg",
	Sprawl = "Sprawl",
	Downblock = "Downblock",
	Reach = "HandFight",
	Parry = "HandFight",
	Snap = "HandFight",
	Clear = "HandFight",
}

local function folder()
	return ReplicatedStorage:FindFirstChild("Animations")
end

-- Animation для слота, если в нём задан id; иначе nil (работает процедурная поза)
function AnimSlots.Get(slot)
	local f = slot and folder()
	local a = f and f:FindFirstChild(slot)
	if not a or not a:IsA("Animation") then
		return nil
	end
	local id = a.AnimationId
	if id == nil or id == "" or id == "rbxassetid://0" then
		return nil
	end
	return a
end

-- Какой слот сейчас уместен для борца.
-- clip — имя текущего клипа процедурной анимации (или nil), positional — в позиции (партер и т.п.),
-- onMat — на ковре, grip — текущий захват ("" если нет)
function AnimSlots.Pick(clip, positional, onMat, grip)
	if positional or not onMat then
		return nil
	end
	if clip then
		return AnimSlots.FromClip[clip]
	end
	if grip and grip ~= "" then
		return "HandFight"
	end
	return "Stance"
end

return AnimSlots
