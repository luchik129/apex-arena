--!nonstrict
-- Локации (зал для тренировок, школьный зал, районный турнир, финал штата) и лобби. Строятся кодом,
-- с упором на естественность: матовые материалы, мягкий свет сверху, деревянные трибуны
-- со зрителями, маты на стенах. Никакого неона и «светящихся» поверхностей.
--
-- Свои модели (например, зал из Creator Store): положи в Workspace папку "Decor_<id локации>"
-- (Decor_gym, Decor_district, Decor_state, Decor_practice) — тогда стены, трибуны и свет этой
-- локации строиться не будут, останутся пол и ковры (на коврах завязана разметка и логика).
-- Координаты локаций — в Shared/Locations.lua.
local Lighting = game:GetService("Lighting")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local Arena = {}
local V = Vector3.new
local RGB = Color3.fromRGB

local function material(name, fallback)
	local ok, m = pcall(function()
		return Enum.Material[name]
	end)
	return ok and m or fallback
end

local VINYL = material("Rubber", Enum.Material.SmoothPlastic) -- ковёр: матовый винил
local PAD = material("Leather", Enum.Material.Fabric) -- маты на стенах

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.CastShadow = true
	for k, v in pairs(props) do
		if k ~= "Parent" then
			p[k] = v
		end
	end
	p.Parent = props.Parent
	return p
end

-- Плоский диск (цилиндр «на боку»)
local function disk(parent, center, diameter, y, color, name)
	return part({
		Name = name or "Disk",
		Shape = Enum.PartType.Cylinder,
		Size = V(0.02, diameter, diameter),
		CFrame = CFrame.new(center + V(0, y, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = VINYL,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
end

local function label(parentPart, face, text, color, font)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	sg.LightInfluence = 1
	sg.Parent = parentPart
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = font or Enum.Font.GothamBold
	t.TextColor3 = color
	t.TextTransparency = 0.1
	t.Parent = sg
	return t
end

-- Один ковёр. center — точка на полу. Возвращает CFrame центра ВЕРХА ковра.
local function buildMat(parent, center, index, schoolName, matColor, accent)
	local M = Config.Mat
	local model = Instance.new("Model")
	model.Name = "Mat" .. index
	model.Parent = parent
	local topY = M.Thickness
	part({
		Name = "Base",
		Size = V(M.Size, M.Thickness, M.Size),
		CFrame = CFrame.new(center + V(0, M.Thickness / 2, 0)),
		Color = matColor,
		Material = VINYL,
		Parent = model,
	})
	local c = center
	local white = RGB(232, 230, 224)
	-- граница 28 футов и центральный круг 10 футов — тонкие белые линии, как на настоящем ковре
	disk(model, c, M.CircleDiameter + 0.34, topY + 0.01, white, "Boundary")
	disk(model, c, M.CircleDiameter, topY + 0.02, matColor, "Inner")
	disk(model, c, M.CenterCircle + 0.22, topY + 0.03, white, "CenterLine")
	disk(model, c, M.CenterCircle, topY + 0.04, matColor, "Center")
	-- стартовые линии: зелёная и красная
	for _, d in ipairs({ { "StartGreen", -0.5, RGB(40, 140, 60) }, { "StartRed", 0.5, RGB(178, 40, 36) } }) do
		part({
			Name = d[1],
			Size = V(3, 0.02, 0.16),
			CFrame = CFrame.new(c + V(0, topY + 0.05, d[2])),
			Color = d[3],
			Material = VINYL,
			CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
			Parent = model,
		})
	end
	-- логотип школы в углу (приглушённый, как напечатанный на виниле)
	local logo = part({
		Name = "Logo",
		Size = V(8, 0.02, 2.4),
		CFrame = CFrame.new(c + V(-15.5, topY + 0.02, -15.5)) * CFrame.Angles(0, math.rad(45), 0),
		Transparency = 1,
		CanCollide = false, CanQuery = false, CanTouch = false,
		Parent = model,
	})
	label(logo, Enum.NormalId.Top, schoolName, accent:Lerp(matColor, 0.35))
	-- столик секретаря: стол на ножках со скатертью
	local tblPos = c + V(0, 0, M.Size / 2 + 4)
	local top = part({
		Name = "ScoreTable",
		Size = V(9, 0.25, 2.6),
		CFrame = CFrame.new(tblPos + V(0, 2.6, 0)),
		Color = RGB(120, 92, 64),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	local skirt = part({
		Name = "Skirt",
		Size = V(9, 2.3, 0.1),
		CFrame = CFrame.new(tblPos + V(0, 1.4, -1.25)),
		Color = RGB(40, 42, 50),
		Material = Enum.Material.Fabric,
		Parent = model,
	})
	label(skirt, Enum.NormalId.Front, "MAT " .. index, RGB(210, 210, 210))
	local _ = top
	return CFrame.new(c + V(0, topY, 0))
end

------------------------------------------------------------------------------------------
-- Зал (локация): стены, пол, маты на стенах, трибуны со зрителями, свет
------------------------------------------------------------------------------------------
local SCHOOLS = {
	{ "WOLVES", RGB(104, 30, 40), RGB(226, 190, 90) },
	{ "TIGERS", RGB(30, 44, 88), RGB(220, 140, 50) },
	{ "EAGLES", RGB(30, 72, 48), RGB(225, 225, 220) },
	{ "RAMS", RGB(46, 46, 50), RGB(200, 60, 50) },
	{ "BULLDOGS", RGB(90, 30, 90), RGB(230, 230, 230) },
	{ "HAWKS", RGB(150, 70, 20), RGB(30, 30, 30) },
}
Arena.Schools = SCHOOLS

-- рубашки болельщиков: школьные цвета + нейтральные
local CROWD_COLORS = {
	RGB(104, 30, 40), RGB(30, 44, 88), RGB(30, 72, 48), RGB(150, 150, 154), RGB(60, 60, 64),
	RGB(200, 196, 186), RGB(150, 70, 20), RGB(226, 190, 90), RGB(90, 30, 90), RGB(40, 90, 130),
}

local function crowdPerson(folder, cf)
	local shirt = CROWD_COLORS[math.random(#CROWD_COLORS)]
	local skin = Config.Colors.Skin[math.random(#Config.Colors.Skin)]
	part({ Name = "Fan", Size = V(1.5, 1.7, 0.9), CFrame = cf * CFrame.new(0, 0.85, 0), Color = shirt,
		Material = Enum.Material.Fabric, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = folder })
	part({ Name = "FanHead", Size = V(0.9, 0.95, 0.9), CFrame = cf * CFrame.new(0, 2.2, 0), Color = skin,
		Material = Enum.Material.SmoothPlastic, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, Parent = folder })
end

-- ряд трибун вдоль оси X (sideSign: +1 — южная стена, -1 — северная)
local function bleacherBlock(folder, O, length, rows, zEdge, sideSign, crowd, budget, rotY)
	local rot = CFrame.Angles(0, rotY or 0, 0)
	for row = 0, rows - 1 do
		local y = 1.4 * (row + 1)
		local z = zEdge + sideSign * row * 3.2
		part({
			Name = "Riser",
			Size = V(length, y - 0.3, 3.2),
			CFrame = CFrame.new(O) * rot * CFrame.new(0, (y - 0.3) / 2, z),
			Color = RGB(52, 52, 56),
			Material = Enum.Material.Metal,
			Parent = folder,
		})
		part({
			Name = "Seat",
			Size = V(length, 0.3, 1.4),
			CFrame = CFrame.new(O) * rot * CFrame.new(0, y - 0.15, z - sideSign * 0.8),
			Color = RGB(184, 140, 92),
			Material = Enum.Material.WoodPlanks,
			Parent = folder,
		})
		if crowd > 0 then
			local n = math.floor(length / 2.4)
			for k = 0, n - 1 do
				if budget.left > 0 and math.random() < crowd then
					budget.left = budget.left - 1
					local x = -length / 2 + 1.2 + k * 2.4 + (math.random() - 0.5) * 0.4
					local cf = CFrame.new(O) * rot * CFrame.new(x, y, z - sideSign * 0.5)
						* CFrame.Angles(0, (sideSign > 0) and 0 or math.pi, 0)
					crowdPerson(folder, cf)
				end
			end
		end
	end
end

local function hiBayLights(folder, O, width, depth, h, count, bright)
	if count <= 0 then
		return
	end
	local cols = (count >= 15) and 5 or 2
	local rowsN = math.max(1, math.floor(count / cols))
	for i = 1, cols do
		for j = 1, rowsN do
			local x = (i - (cols + 1) / 2) * (width / (cols + 0.5))
			local z = (j - (rowsN + 1) / 2) * (depth / (rowsN + 1.2)) - 6
			local pos = O + V(x, h - 4, z)
			part({
				Name = "LampHousing",
				Shape = Enum.PartType.Cylinder,
				Size = V(1.2, 2.6, 2.6),
				CFrame = CFrame.new(pos + V(0, 0.6, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				Color = RGB(60, 62, 66),
				Material = Enum.Material.Metal,
				CanCollide = false,
				CastShadow = false,
				Parent = folder,
			})
			local diffuser = part({
				Name = "Lamp",
				Shape = Enum.PartType.Cylinder,
				Size = V(0.1, 2.2, 2.2),
				CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)),
				Color = RGB(196, 192, 182), -- не белое пятно над головой
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CastShadow = false,
				Parent = folder,
			})
			local l = Instance.new("SpotLight")
			l.Face = Enum.NormalId.Left -- у цилиндра «на боку» левая грань смотрит вниз
			l.Brightness = bright
			l.Range = math.max(36, h + 8)
			l.Angle = 95
			l.Shadows = (j == math.ceil(rowsN / 2)) -- тени только от средних ламп (дёшево для телефона)
			l.Color = RGB(255, 241, 220)
			l.Parent = diffuser
		end
	end
end

-- низкий потолок с панелями (зал для тренировок)
local function panelLights(folder, O, width, depth, h, count, bright)
	for i = 1, count do
		local x = (i - (count + 1) / 2) * (width / (count + 0.6))
		for _, z in ipairs({ -depth * 0.22, depth * 0.22 }) do
			local p = part({
				Name = "Panel",
				Size = V(8, 0.2, 3),
				CFrame = CFrame.new(O + V(x, h - 0.15, z)),
				Color = RGB(200, 200, 196),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CastShadow = false,
				Parent = folder,
			})
			local l = Instance.new("SpotLight")
			l.Face = Enum.NormalId.Bottom
			l.Brightness = bright
			l.Range = h + 10
			l.Angle = 110
			l.Shadows = (i == math.ceil(count / 2))
			l.Color = RGB(244, 246, 255)
			l.Parent = p
		end
	end
end

-- прожекторы на ковёр (финал штата): мягкие, широкие — ковёр в свете, трибуны в полутьме
local function arenaSpots(folder, O, matCF, h)
	local c = matCF.Position
	for k = 0, 3 do
		local a = k * math.pi / 2 + math.pi / 4
		local pos = O + V(math.cos(a) * 26, h - 6, math.sin(a) * 26) + V(c.X - O.X, 0, c.Z - O.Z)
		local p = part({
			Name = "Spot",
			Size = V(1.6, 1.6, 2.4),
			CFrame = CFrame.lookAt(pos, c),
			Color = RGB(40, 40, 44),
			Material = Enum.Material.Metal,
			CanCollide = false,
			CastShadow = false,
			Parent = folder,
		})
		local l = Instance.new("SpotLight")
		l.Face = Enum.NormalId.Front
		l.Brightness = 1.5
		l.Range = 75
		l.Angle = 32
		l.Shadows = (k == 0)
		l.Color = RGB(255, 246, 230)
		l.Parent = p
	end
	-- слабый общий свет над трибунами, чтобы было видно зрителей
	for k = -1, 1, 2 do
		local p = part({ Name = "HouseLight", Size = V(2, 0.4, 2), CFrame = CFrame.new(O + V(0, h - 2, k * 40)),
			Color = RGB(60, 60, 64), CanCollide = false, CastShadow = false, Parent = folder })
		local l = Instance.new("PointLight")
		l.Brightness = 0.5
		l.Range = 60
		l.Color = RGB(210, 200, 190)
		l.Parent = p
	end
end

-- подвесное табло над ковром (финал) — четыре стороны с названием турнира
local function centerHung(folder, O, h, text, col, txtCol)
	local box = part({ Name = "CenterHung", Size = V(14, 6, 14), CFrame = CFrame.new(O + V(0, h - 12, 0)),
		Color = col, Material = Enum.Material.Metal, CanCollide = false, CastShadow = false, Parent = folder })
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		label(box, face, text, txtCol)
	end
	part({ Name = "Cable", Size = V(0.2, 10, 0.2), CFrame = CFrame.new(O + V(0, h - 4, 0)), Color = RGB(30, 30, 30),
		CanCollide = false, CastShadow = false, Parent = folder })
end

-- Построить локацию-зал. Возвращает { mats = {CFrame...}, spectator = CFrame }
function Arena.BuildLocation(def)
	local s = def.style
	local O = def.origin
	local folder = Instance.new("Folder")
	folder.Name = "Loc_" .. def.id
	folder.Parent = workspace
	local W, D, H = s.width, s.depth, s.height

	-- пол
	local floorCol, floorMat = RGB(198, 160, 112), Enum.Material.WoodPlanks
	if s.floor == "mats" then
		floorCol, floorMat = s.pads, VINYL
	elseif s.floor == "dark" then
		floorCol, floorMat = RGB(34, 34, 38), Enum.Material.Concrete
	end
	part({ Name = "Floor", Size = V(W, 2, D), CFrame = CFrame.new(O + V(0, -1, 0)), Color = floorCol, Material = floorMat, Parent = folder })

	local custom = workspace:FindFirstChild("Decor_" .. def.id)
	if not custom then
		-- стены и потолок
		local wallMat = Enum.Material.Concrete
		for _, w in ipairs({
			{ V(W, H, 2), V(0, H / 2, -D / 2) }, { V(W, H, 2), V(0, H / 2, D / 2) },
			{ V(2, H, D), V(-W / 2, H / 2, 0) }, { V(2, H, D), V(W / 2, H / 2, 0) },
		}) do
			part({ Name = "Wall", Size = w[1], CFrame = CFrame.new(O + w[2]), Color = s.wall, Material = wallMat, Parent = folder })
		end
		part({ Name = "Ceiling", Size = V(W, 1, D), CFrame = CFrame.new(O + V(0, H + 0.5, 0)),
			Color = (s.floor == "dark") and RGB(20, 20, 24) or RGB(58, 58, 62), Material = Enum.Material.Concrete, Parent = folder })
		-- маты на стенах
		local padH = (s.floor == "mats") and 6 or 7
		part({ Name = "PadN", Size = V(W - 4, padH, 0.5), CFrame = CFrame.new(O + V(0, padH / 2, -D / 2 + 1.25)), Color = s.pads, Material = PAD, Parent = folder })
		part({ Name = "PadW", Size = V(0.5, padH, D - 4), CFrame = CFrame.new(O + V(-W / 2 + 1.25, padH / 2, 0)), Color = s.pads, Material = PAD, Parent = folder })
		part({ Name = "PadE", Size = V(0.5, padH, D - 4), CFrame = CFrame.new(O + V(W / 2 - 1.25, padH / 2, 0)), Color = s.pads, Material = PAD, Parent = folder })
		if s.floor == "mats" then
			part({ Name = "PadS", Size = V(W - 4, padH, 0.5), CFrame = CFrame.new(O + V(0, padH / 2, D / 2 - 1.25)), Color = s.pads, Material = PAD, Parent = folder })
		end

		-- фермы под потолком (высокие залы)
		if H > 24 then
			local trussCol = (s.floor == "dark") and RGB(30, 30, 34) or RGB(70, 72, 78)
			for i = -2, 2 do
				local z = i * (D / 5)
				part({ Name = "Truss", Size = V(W, 1.2, 0.6), CFrame = CFrame.new(O + V(0, H - 2.5, z)), Color = trussCol, Material = Enum.Material.Metal, CastShadow = false, Parent = folder })
			end
		end

		-- баннер / надпись турнира
		if s.banner and not s.spot then
			local banner = part({ Name = "Banner", Size = V(math.min(46, W * 0.4), 6, 0.15),
				CFrame = CFrame.new(O + V(0, math.min(H - 6, 20), -D / 2 + 1.1)), Color = s.bannerColor, Material = Enum.Material.Fabric, Parent = folder })
			label(banner, Enum.NormalId.Back, s.banner, s.bannerText)
			label(banner, Enum.NormalId.Front, s.banner, s.bannerText)
		end
		-- флаги школ по стенам
		if s.flags then
			for i, sch in ipairs(SCHOOLS) do
				local x = (i - (#SCHOOLS + 1) / 2) * (W / (#SCHOOLS + 1))
				local fl = part({ Name = "Flag", Size = V(6, 9, 0.12), CFrame = CFrame.new(O + V(x, H - 12, D / 2 - 1.2)),
					Color = sch[2], Material = Enum.Material.Fabric, CastShadow = false, Parent = folder })
				label(fl, Enum.NormalId.Front, sch[1], sch[3])
				label(fl, Enum.NormalId.Back, sch[1], sch[3])
			end
		end

		-- трибуны со зрителями
		local budget = { left = math.floor(320 * (s.crowd or 0) + 0.5) }
		if s.bleachers > 0 then
			local rows = s.bleachers
			bleacherBlock(folder, O, W - 24, rows, D / 2 - 6 - (rows - 1) * 3.2, 1, s.crowd or 0, budget)
			if s.spot or (s.crowd or 0) >= 0.5 then
				-- большие залы: трибуны и с северной стороны
				bleacherBlock(folder, O, W - 24, math.max(3, rows - 3), -D / 2 + 6 + (math.max(3, rows - 3) - 1) * 3.2, -1, s.crowd or 0, budget)
			end
		end

		-- свет
		if s.floor == "mats" then
			panelLights(folder, O, W, D, H, s.lamps, s.lampBright)
		else
			hiBayLights(folder, O, W, D, H, s.lamps, s.lampBright)
		end
	end

	-- ковры
	local mats = {}
	local spacing = Config.Mat.Size + 8
	local n = def.mats or 1
	local startX = -spacing * (n - 1) / 2
	local zMat = (n > 1 or not s.spot) and -4 or 0
	for i = 1, n do
		local sch = SCHOOLS[((def.schoolOffset or 0) + i - 1) % #SCHOOLS + 1]
		local center = O + V(startX + (i - 1) * spacing, 0, zMat)
		mats[i] = buildMat(folder, center, i, sch[1], sch[2], sch[3])
	end
	if s.spot and not custom then
		arenaSpots(folder, O, mats[1], H)
		centerHung(folder, mats[1].Position - V(0, mats[1].Position.Y, 0), H, s.banner or "", s.bannerColor, s.bannerText)
	end

	-- зрители появляются на верхнем ряду южных трибун (или у стены, если трибун нет)
	local specCF
	if s.bleachers > 0 then
		local topY = 1.4 * s.bleachers
		specCF = CFrame.lookAt(O + V(0, topY + 3, D / 2 - 8), O + V(0, 2, 0))
	else
		specCF = CFrame.lookAt(O + V(0, 3, D / 2 - 8), O + V(0, 2, 0))
	end
	return { mats = mats, spectator = specCF, folder = folder }
end

------------------------------------------------------------------------------------------
-- Лобби: холл со шкафчиками, витриной кубков, тремя «площадками» режимов и досками рекордов
------------------------------------------------------------------------------------------
local function board(folder, cf, size, title, accent)
	local p = part({ Name = "Board_" .. title, Size = size, CFrame = cf, Color = RGB(22, 24, 30), Material = Enum.Material.SmoothPlastic, Parent = folder })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.LightInfluence = 0.4
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.Name = "Title"
	t.BackgroundColor3 = accent
	t.BorderSizePixel = 0
	t.Size = UDim2.new(1, 0, 0.13, 0)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = RGB(20, 20, 24)
	t.Text = title
	t.Parent = sg
	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.new(0.04, 0, 0.16, 0)
	list.Size = UDim2.new(0.92, 0, 0.82, 0)
	list.Parent = sg
	for i = 1, 10 do
		local row = Instance.new("TextLabel")
		row.Name = "Row" .. i
		row.BackgroundTransparency = 1
		row.Position = UDim2.new(0, 0, (i - 1) / 10, 0)
		row.Size = UDim2.new(1, 0, 0.1, -2)
		row.Font = (i <= 3) and Enum.Font.GothamBlack or Enum.Font.GothamBold
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = (i == 1) and RGB(240, 210, 110) or ((i <= 3) and RGB(225, 225, 230) or RGB(180, 180, 186))
		row.Text = ""
		row.Parent = list
	end
	return sg
end

local function pad(folder, center, color, title, sub)
	local base = part({ Name = "PadBase", Shape = Enum.PartType.Cylinder, Size = V(0.4, 11, 11),
		CFrame = CFrame.new(center + V(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = RGB(40, 40, 46),
		Material = Enum.Material.SmoothPlastic, Parent = folder })
	local ring = part({ Name = "PadRing", Shape = Enum.PartType.Cylinder, Size = V(0.42, 9.6, 9.6),
		CFrame = CFrame.new(center + V(0, 0.21, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = color,
		Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = folder })
	local inner = part({ Name = "PadInner", Shape = Enum.PartType.Cylinder, Size = V(0.44, 8.4, 8.4),
		CFrame = CFrame.new(center + V(0, 0.22, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = RGB(46, 46, 52),
		Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = folder })
	-- зона касания (невидимая, чуть выше пола)
	local touch = part({ Name = "PadTouch", Size = V(8, 3, 8), CFrame = CFrame.new(center + V(0, 1.6, 0)),
		Transparency = 1, CanCollide = false, CanTouch = true, CanQuery = false, Parent = folder })
	-- вывеска над площадкой
	local sign = part({ Name = "PadSign", Size = V(10, 3, 0.3), CFrame = CFrame.new(center + V(0, 9, -5.5)),
		Color = RGB(22, 24, 30), Material = Enum.Material.SmoothPlastic, Parent = folder })
	label(sign, Enum.NormalId.Front, title, color, Enum.Font.GothamBlack)
	local subSign = part({ Name = "PadSub", Size = V(10, 1.1, 0.3), CFrame = CFrame.new(center + V(0, 6.9, -5.5)),
		Transparency = 1, CanCollide = false, Parent = folder })
	label(subSign, Enum.NormalId.Front, sub, RGB(200, 200, 206))
	part({ Name = "SignPost", Size = V(0.4, 7.6, 0.4), CFrame = CFrame.new(center + V(-4.4, 3.8, -5.5)), Color = RGB(60, 62, 66), Material = Enum.Material.Metal, Parent = folder })
	part({ Name = "SignPost", Size = V(0.4, 7.6, 0.4), CFrame = CFrame.new(center + V(4.4, 3.8, -5.5)), Color = RGB(60, 62, 66), Material = Enum.Material.Metal, Parent = folder })
	local _ = { base, ring, inner }
	return touch
end

function Arena.BuildLobby(def)
	local O = def.origin
	local W, H, D = def.size.X, def.size.Y, def.size.Z
	local folder = Instance.new("Folder")
	folder.Name = "Loc_lobby"
	folder.Parent = workspace

	-- пол: светлый паркет и большой круг-логотип
	part({ Name = "Floor", Size = V(W, 2, D), CFrame = CFrame.new(O + V(0, -1, 0)), Color = RGB(206, 172, 126), Material = Enum.Material.WoodPlanks, Parent = folder })
	disk(folder, O + V(0, 0, 6), 30, 0.01, RGB(110, 32, 42), "Logo")
	disk(folder, O + V(0, 0, 6), 26, 0.02, RGB(206, 172, 126), "LogoIn")
	local logo = part({ Name = "LogoText", Size = V(22, 0.02, 6), CFrame = CFrame.new(O + V(0, 0.03, 6)), Transparency = 1,
		CanCollide = false, CanQuery = false, CanTouch = false, Parent = folder })
	label(logo, Enum.NormalId.Top, "FOLKSTYLE", RGB(110, 32, 42), Enum.Font.GothamBlack)

	-- стены (кирпич, приглушённо), потолок, полоса школьного цвета
	for _, w in ipairs({
		{ V(W, H, 2), V(0, H / 2, -D / 2) }, { V(W, H, 2), V(0, H / 2, D / 2) },
		{ V(2, H, D), V(-W / 2, H / 2, 0) }, { V(2, H, D), V(W / 2, H / 2, 0) },
	}) do
		part({ Name = "Wall", Size = w[1], CFrame = CFrame.new(O + w[2]), Color = RGB(150, 120, 104), Material = Enum.Material.Brick, Parent = folder })
	end
	part({ Name = "Ceiling", Size = V(W, 1, D), CFrame = CFrame.new(O + V(0, H + 0.5, 0)), Color = RGB(70, 70, 74), Material = Enum.Material.Concrete, Parent = folder })
	part({ Name = "Stripe", Size = V(W - 4, 1.6, 0.3), CFrame = CFrame.new(O + V(0, 4.5, -D / 2 + 1.1)), Color = RGB(110, 32, 42), Material = Enum.Material.SmoothPlastic, Parent = folder })
	hiBayLights(folder, O, W, D, H, 10, 0.75)

	-- шкафчики вдоль восточной стены
	for i = 0, 15 do
		local z = -D / 2 + 14 + i * 2.2
		local l = part({ Name = "Locker", Size = V(1.6, 7, 2.1), CFrame = CFrame.new(O + V(W / 2 - 1.9, 3.5, z)),
			Color = (i % 2 == 0) and RGB(110, 32, 42) or RGB(98, 28, 38), Material = Enum.Material.Metal, Parent = folder })
		local _ = l
	end
	-- скамейки
	for i = 0, 2 do
		part({ Name = "Bench", Size = V(2, 1.6, 12), CFrame = CFrame.new(O + V(W / 2 - 8, 0.8, -D / 2 + 22 + i * 14)),
			Color = RGB(150, 112, 74), Material = Enum.Material.Wood, Parent = folder })
	end

	-- витрина кубков у западной стены
	local caseCF = CFrame.new(O + V(-W / 2 + 4, 0, 26))
	part({ Name = "CaseBase", Size = V(4, 3, 16), CFrame = caseCF * CFrame.new(0, 1.5, 0), Color = RGB(90, 62, 40), Material = Enum.Material.Wood, Parent = folder })
	part({ Name = "CaseGlass", Size = V(4, 6, 16), CFrame = caseCF * CFrame.new(0, 6, 0), Color = RGB(200, 220, 230),
		Transparency = 0.8, Material = Enum.Material.Glass, CanCollide = true, CastShadow = false, Parent = folder })
	for i = -3, 3 do
		local gold = RGB(196, 160, 70)
		part({ Name = "TrophyCup", Shape = Enum.PartType.Cylinder, Size = V(1.4, 1.1, 1.1),
			CFrame = caseCF * CFrame.new(0, 4.6 + (i % 2) * 0.4, i * 2) * CFrame.Angles(0, 0, math.rad(90)), Color = gold,
			Material = Enum.Material.Metal, CanCollide = false, Parent = folder })
		part({ Name = "TrophyBase", Size = V(1, 0.8, 1), CFrame = caseCF * CFrame.new(0, 3.4, i * 2), Color = RGB(40, 30, 24),
			Material = Enum.Material.Wood, CanCollide = false, Parent = folder })
	end
	local caseSign = part({ Name = "CaseSign", Size = V(0.3, 1.6, 12), CFrame = caseCF * CFrame.new(1.8, 9.8, 0), Color = RGB(22, 24, 30), Parent = folder })
	label(caseSign, Enum.NormalId.Right, "STATE CHAMPIONS", RGB(226, 190, 90), Enum.Font.GothamBlack)

	-- площадки режимов (встать = выбрать режим)
	local pads = {
		ranked = pad(folder, O + V(-30, 0, -14), RGB(226, 186, 80), "RANKED 1v1", "vs a real wrestler · rating"),
		bot = pad(folder, O + V(0, 0, -14), RGB(96, 150, 220), "PRACTICE", "vs bot · easy / med / hard"),
		tutorial = pad(folder, O + V(30, 0, -14), RGB(110, 200, 130), "TUTORIAL", "learn in 3 minutes"),
	}

	-- доски рекордов на северной стене + доска сервера на западной
	local boards = {
		rating = board(folder, CFrame.new(O + V(-36, 14, -D / 2 + 1.3)), V(22, 13, 0.4), "TOP RATING", RGB(226, 186, 80)),
		wins = board(folder, CFrame.new(O + V(0, 14, -D / 2 + 1.3)), V(22, 13, 0.4), "MOST WINS", RGB(110, 170, 220)),
		pins = board(folder, CFrame.new(O + V(36, 14, -D / 2 + 1.3)), V(22, 13, 0.4), "MOST PINS", RGB(230, 120, 90)),
		server = board(folder, CFrame.new(O + V(-W / 2 + 1.3, 10, -14)) * CFrame.Angles(0, math.rad(90), 0), V(24, 12, 0.4), "IN THIS GYM", RGB(150, 200, 150)),
		live = board(folder, CFrame.new(O + V(-W / 2 + 1.3, 10, -40)) * CFrame.Angles(0, math.rad(90), 0), V(20, 10, 0.4), "LIVE MATCHES", RGB(220, 90, 80)),
	}

	-- точка появления
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Size = V(12, 1, 12)
	spawn.CFrame = CFrame.new(O + V(0, -0.45, 30))
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Duration = 0
	spawn.Parent = folder

	return {
		folder = folder,
		spawn = CFrame.lookAt(O + V(0, 3.5, 30), O + V(0, 3.5, 0)),
		pads = pads,
		boards = boards,
	}
end

------------------------------------------------------------------------------------------
-- Свет «по умолчанию» (сервер). Каждая локация на клиенте подстраивает его под себя.
------------------------------------------------------------------------------------------
function Arena.SetupLighting()
	-- спокойный ровный свет: без bloom, без бликов, экспозиция чуть ниже нейтральной
	Lighting.ClockTime = 13
	Lighting.Brightness = 0.6
	Lighting.Ambient = RGB(64, 62, 60)
	Lighting.OutdoorAmbient = RGB(72, 70, 68)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.05 -- винил ковра не бликует
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.4
	Lighting.ExposureCompensation = -0.25
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("BloomEffect") or c:IsA("SunRaysEffect") or c:IsA("ColorCorrectionEffect") or c:IsA("DepthOfFieldEffect") then
			c:Destroy()
		end
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "GymGrade"
	cc.Saturation = -0.08
	cc.Contrast = 0.04
	cc.Brightness = -0.03
	cc.TintColor = RGB(255, 250, 244)
	cc.Parent = Lighting
	-- bloom намеренно нет: он и давал «свечение»
end

-- Совместимость: один зал с N коврами (используется в тестах)
function Arena.Build(matCount)
	local def = {
		id = "gym", origin = V(0, 0, 0), mats = matCount,
		style = { width = 120, depth = 110, height = 40, wall = RGB(172, 166, 154), floor = "wood", pads = RGB(38, 56, 92),
			bleachers = 6, crowd = 0, banner = "WOLVES WRESTLING", bannerColor = RGB(110, 32, 42),
			bannerText = RGB(226, 190, 90), lamps = 15, lampBright = 0.85 },
	}
	Arena.SetupLighting()
	local r = Arena.BuildLocation(def)
	return r.mats, r.spectator
end

return Arena
