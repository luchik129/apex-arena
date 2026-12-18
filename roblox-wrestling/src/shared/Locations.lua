--!nonstrict
-- Локации. Все стоят в одном месте (place) далеко друг от друга; игрока переносят между ними.
-- Свет у каждой свой: клиент сам плавно меняет Lighting, когда камера в локации
-- (свойства Lighting, заданные на клиенте, видны только этому игроку).
local Locations = {}
local V = Vector3.new
local RGB = Color3.fromRGB

Locations.List = {
	{
		id = "lobby",
		title = "FIELDHOUSE",
		subtitle = "Lobby",
		origin = V(0, 0, 0),
		size = V(150, 30, 110), -- ширина, высота, глубина
		light = { ClockTime = 14, Brightness = 0.7, Ambient = RGB(70, 66, 62), OutdoorAmbient = RGB(80, 76, 72),
			Exposure = -0.15, Saturation = -0.02, Contrast = 0.04, Tint = RGB(255, 247, 236) },
	},
	{
		id = "practice",
		title = "WRESTLING ROOM",
		subtitle = "Practice · vs Bot",
		origin = V(600, 0, 0),
		mats = 2,
		style = {
			width = 120, depth = 70, height = 18, wall = RGB(150, 146, 138), floor = "mats", pads = RGB(150, 34, 40),
			bleachers = 0, crowd = 0, banner = "WOLVES WRESTLING ROOM", bannerColor = RGB(30, 30, 34),
			bannerText = RGB(220, 220, 220), lamps = 4, lampBright = 0.8, spot = false,
		},
		light = { ClockTime = 14, Brightness = 0.55, Ambient = RGB(66, 64, 62), OutdoorAmbient = RGB(70, 70, 70),
			Exposure = -0.2, Saturation = -0.1, Contrast = 0.05, Tint = RGB(250, 250, 255) },
	},
	{
		id = "gym",
		title = "HIGH SCHOOL GYM",
		subtitle = "Dual meet",
		origin = V(1200, 0, 0),
		mats = 2,
		style = {
			width = 120, depth = 110, height = 40, wall = RGB(172, 166, 154), floor = "wood", pads = RGB(38, 56, 92),
			bleachers = 6, crowd = 0.25, banner = "WOLVES WRESTLING", bannerColor = RGB(110, 32, 42),
			bannerText = RGB(226, 190, 90), lamps = 15, lampBright = 0.85, spot = false,
		},
		light = { ClockTime = 13, Brightness = 0.6, Ambient = RGB(64, 62, 60), OutdoorAmbient = RGB(72, 70, 68),
			Exposure = -0.25, Saturation = -0.08, Contrast = 0.04, Tint = RGB(255, 250, 244) },
	},
	{
		id = "district",
		title = "DISTRICT TOURNAMENT",
		subtitle = "Ranked · Conference+",
		origin = V(1800, 0, 0),
		mats = 2,
		style = {
			width = 150, depth = 130, height = 46, wall = RGB(120, 124, 132), floor = "wood", pads = RGB(30, 34, 40),
			bleachers = 9, crowd = 0.55, banner = "DISTRICT 7 CHAMPIONSHIPS", bannerColor = RGB(24, 44, 92),
			bannerText = RGB(236, 236, 236), lamps = 15, lampBright = 0.95, spot = false, flags = true,
		},
		light = { ClockTime = 13, Brightness = 0.55, Ambient = RGB(60, 60, 64), OutdoorAmbient = RGB(66, 66, 70),
			Exposure = -0.2, Saturation = -0.03, Contrast = 0.06, Tint = RGB(250, 250, 255) },
	},
	{
		id = "state",
		title = "STATE FINALS",
		subtitle = "Ranked · Regional+",
		origin = V(2400, 0, 0),
		mats = 1,
		style = {
			width = 170, depth = 150, height = 56, wall = RGB(40, 42, 48), floor = "dark", pads = RGB(20, 22, 26),
			bleachers = 12, crowd = 0.8, banner = "STATE CHAMPIONSHIPS · FINALS", bannerColor = RGB(16, 16, 20),
			bannerText = RGB(226, 196, 110), lamps = 0, lampBright = 0, spot = true, flags = true,
		},
		-- тёмный зал, свет только на ковре (прожекторы мягкие — не слепят)
		light = { ClockTime = 0, Brightness = 0, Ambient = RGB(36, 36, 42), OutdoorAmbient = RGB(30, 30, 36),
			Exposure = 0.1, Saturation = 0.02, Contrast = 0.1, Tint = RGB(255, 250, 240) },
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
