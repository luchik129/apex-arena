--!nonstrict
-- Мир уже лежит в Workspace/World (модели из assets/world/*.rbxmx, видны в Studio без Play).
-- Здесь ничего не строится: только находим ковры, точки появления, площадки и табло.
local Locations = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Locations"))

local World = {}

local function root()
	local w = workspace:WaitForChild("World", 30)
	assert(w, "Workspace/World не найден: собери место из default.project.json (rojo build)")
	return w
end

local function locFolder(def)
	local f = root():WaitForChild(def.folder, 30)
	assert(f, "Workspace/World/" .. tostring(def.folder) .. " не найден")
	return f
end

-- Верх ковра: центр верхней грани детали Base модели MatN
local function matTop(mat)
	local base = mat.PrimaryPart or mat:FindFirstChild("Base")
	return CFrame.new(base.Position + Vector3.new(0, base.Size.Y / 2, 0))
end

-- Зал: { mats = {CFrame верха ковра по MatIndex}, spectator = CFrame, folder }
function World.Location(def)
	local folder = locFolder(def)
	local list = {}
	for _, m in ipairs(folder:WaitForChild("Mats"):GetChildren()) do
		if m:IsA("Model") and m:GetAttribute("MatIndex") then
			table.insert(list, m)
		end
	end
	table.sort(list, function(a, b)
		return a:GetAttribute("MatIndex") < b:GetAttribute("MatIndex")
	end)
	local mats = {}
	for i, m in ipairs(list) do
		mats[i] = matTop(m)
	end
	local spec = folder:WaitForChild("Markers"):FindFirstChild("SpectatorPoint")
	return { mats = mats, spectator = spec and spec.CFrame or CFrame.new(def.origin + Vector3.new(0, 5, 0)), folder = folder }
end

-- Лобби: { folder, spawn = CFrame (куда ставить игрока), pads = {kind = PadTouch}, boards = {key = SurfaceGui} }
function World.Lobby(def)
	local folder = locFolder(def)
	local pads, boards = {}, {}
	for _, d in ipairs(folder:WaitForChild("Pads"):GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("Pad") then
			pads[d:GetAttribute("Pad")] = d
		end
	end
	for _, d in ipairs(folder:WaitForChild("Boards"):GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("Board") then
			boards[d:GetAttribute("Board")] = d:FindFirstChildOfClass("SurfaceGui")
		end
	end
	local sp = folder:WaitForChild("Markers"):WaitForChild("LobbySpawn")
	return {
		folder = folder,
		spawn = sp.CFrame * CFrame.new(0, 3.95, 0), -- над точкой, лицом к площадкам
		pads = pads,
		boards = boards,
	}
end

function World.Defs()
	return Locations.List
end

return World
