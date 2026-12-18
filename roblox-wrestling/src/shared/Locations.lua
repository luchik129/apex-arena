--!nonstrict
-- Локации. Все стоят в одном месте (place) далеко друг от друга; игрока переносят между ними.
-- Геометрия каждой — готовая модель Workspace/World/<folder> (assets/world/*.rbxmx), её видно
-- и в Studio без Play. Здесь — только данные: где локация, как называется, какой у неё свет.
-- Свет у каждой свой: клиент плавно меняет Lighting, когда камера в локации (видно только
-- этому игроку). Базовый свет (он же в режиме редактирования Studio) — в default.project.json.
local Locations = {}
local V = Vector3.new
local RGB = Color3.fromRGB

Locations.List = {
	{
		id = "lobby",
		folder = "Lobby",
		title = "FIELDHOUSE",
		subtitle = "Lobby",
		origin = V(0, 0, 0),
		size = V(150, 30, 110), -- ширина, высота, глубина
		light = { ClockTime = 14, Brightness = 2, Ambient = RGB(112, 108, 102), OutdoorAmbient = RGB(140, 138, 134),
			Exposure = 0, Saturation = 0, Contrast = 0.04, Tint = RGB(255, 250, 244) },
	},
	{
		id = "practice",
		folder = "WrestlingRoom",
		title = "WRESTLING ROOM",
		subtitle = "Practice · vs Bot",
		origin = V(600, 0, 0),
		mats = 2,
		style = {
			width = 120, depth = 70, height = 18, wall = RGB(150, 146, 138), floor = "mats", pads = RGB(150, 34, 40),
			bleachers = 0, crowd = 0, banner = "WOLVES WRESTLING ROOM", bannerColor = RGB(30, 30, 34),
			bannerText = RGB(220, 220, 220), lamps = 4, lampBright = 2.0, spot = false,
		},
		light = { ClockTime = 14, Brightness = 2, Ambient = RGB(108, 108, 112), OutdoorAmbient = RGB(136, 136, 140),
			Exposure = 0.05, Saturation = -0.04, Contrast = 0.05, Tint = RGB(252, 252, 255) },
	},
	{
		id = "gym",
		folder = "Gym",
		title = "HIGH SCHOOL GYM",
		subtitle = "Dual meet",
		origin = V(1200, 0, 0),
		mats = 2,
		style = {
			width = 120, depth = 110, height = 40, wall = RGB(172, 166, 154), floor = "wood", pads = RGB(38, 56, 92),
			bleachers = 6, crowd = 0.25, banner = "WOLVES WRESTLING", bannerColor = RGB(110, 32, 42),
			bannerText = RGB(226, 190, 90), lamps = 15, lampBright = 2.2, spot = false,
		},
		light = { ClockTime = 14, Brightness = 2, Ambient = RGB(110, 106, 100), OutdoorAmbient = RGB(138, 136, 132),
			Exposure = 0, Saturation = -0.02, Contrast = 0.05, Tint = RGB(255, 250, 244) },
	},
	{
		id = "district",
		folder = "District",
		title = "DISTRICT TOURNAMENT",
		subtitle = "Ranked · Conference+",
		origin = V(1800, 0, 0),
		mats = 2,
		style = {
			width = 150, depth = 130, height = 46, wall = RGB(120, 124, 132), floor = "wood", pads = RGB(30, 34, 40),
			bleachers = 9, crowd = 0.55, banner = "DISTRICT 7 CHAMPIONSHIPS", bannerColor = RGB(24, 44, 92),
			bannerText = RGB(236, 236, 236), lamps = 15, lampBright = 2.4, spot = false, flags = true,
		},
		light = { ClockTime = 14, Brightness = 2, Ambient = RGB(104, 104, 110), OutdoorAmbient = RGB(132, 132, 138),
			Exposure = 0, Saturation = 0, Contrast = 0.06, Tint = RGB(252, 252, 255) },
	},
	{
		id = "state",
		folder = "StateFinals",
		title = "STATE FINALS",
		subtitle = "Ranked · Regional+",
		origin = V(2400, 0, 0),
		mats = 1,
		style = {
			width = 170, depth = 150, height = 56, wall = RGB(62, 64, 72), floor = "dark", pads = RGB(20, 22, 26),
			bleachers = 12, crowd = 0.8, banner = "STATE CHAMPIONSHIPS · FINALS", bannerColor = RGB(16, 16, 20),
			bannerText = RGB(226, 196, 110), lamps = 0, lampBright = 0, spot = true, flags = true,
		},
		-- зал темнее остальных, ковёр в мягких прожекторах; трибуны всё равно видно
		light = { ClockTime = 14, Brightness = 1.5, Ambient = RGB(84, 84, 92), OutdoorAmbient = RGB(110, 110, 118),
			Exposure = 0, Saturation = 0.02, Contrast = 0.08, Tint = RGB(255, 250, 240) },
	},
}

Locations.ById = {}
for _, l in ipairs(Locations.List) do
	Locations.ById[l.id] = l
end

-- В какой локации точка (по прямоугольнику вокруг origin)
function Locations.At(pos)
	for _, l in ipairs(Locations.List) do
		local s = l.style and V(l.style.width, l.style.height, l.style.depth) or l.size
		local d = pos - l.origin
		if math.abs(d.X) <= s.X / 2 + 6 and math.abs(d.Z) <= s.Z / 2 + 6 and d.Y > -20 and d.Y < s.Y + 30 then
			return l
		end
	end
	return nil
end

return Locations
