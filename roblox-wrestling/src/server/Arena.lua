--!nonstrict
-- Школьный спортзал и ковры. Строится кодом, но с упором на естественность, а не на детали:
-- матовые материалы, тёплый свет сверху с мягкими тенями, деревянные трибуны, маты на стенах,
-- фермы под потолком. Никакого неона и «светящихся» поверхностей.
--
-- Свои модели (например, трибуны/зал из Creator Store): положи в Workspace модель или папку
-- с именем "GymDecor" — тогда стены, трибуны и потолок отсюда строиться не будут, останутся
-- только пол и ковры (ковры должны оставаться нашими: на них завязана разметка и логика).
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

local function buildRoom(folder, width, depth, h)
	-- стены: светлый крашеный блок + маты по низу
	local wallColor = RGB(172, 166, 154) -- приглушённый крашеный блок: светлые стены слепили
	local wallMat = Enum.Material.Concrete
	local walls = {
		{ "WallN", V(width, h, 2), CFrame.new(0, h / 2, -depth / 2) },
		{ "WallS", V(width, h, 2), CFrame.new(0, h / 2, depth / 2) },
		{ "WallW", V(2, h, depth), CFrame.new(-width / 2, h / 2, 0) },
		{ "WallE", V(2, h, depth), CFrame.new(width / 2, h / 2, 0) },
	}
	for _, w in ipairs(walls) do
		part({ Name = w[1], Size = w[2], CFrame = w[3], Color = wallColor, Material = wallMat, Parent = folder })
	end
	-- маты на стенах (синие, до 7 студов)
	local padCol = RGB(38, 56, 92)
	part({ Name = "PadN", Size = V(width - 4, 7, 0.5), CFrame = CFrame.new(0, 3.5, -depth / 2 + 1.25), Color = padCol, Material = PAD, Parent = folder })
	part({ Name = "PadW", Size = V(0.5, 7, depth - 4), CFrame = CFrame.new(-width / 2 + 1.25, 3.5, 0), Color = padCol, Material = PAD, Parent = folder })
	part({ Name = "PadE", Size = V(0.5, 7, depth - 4), CFrame = CFrame.new(width / 2 - 1.25, 3.5, 0), Color = padCol, Material = PAD, Parent = folder })
	-- полоса школьного цвета над матами
	part({ Name = "StripeN", Size = V(width - 4, 1.2, 0.3), CFrame = CFrame.new(0, 8.4, -depth / 2 + 1.1), Color = RGB(110, 32, 42), Material = wallMat, Parent = folder })

	-- потолок и фермы
	part({ Name = "Ceiling", Size = V(width, 1, depth), CFrame = CFrame.new(0, h + 0.5, 0), Color = RGB(58, 58, 62), Material = Enum.Material.Concrete, Parent = folder })
	local trussCol = RGB(70, 72, 78)
	for i = -2, 2 do
		local z = i * (depth / 5)
		part({ Name = "Truss", Size = V(width, 1.2, 0.6), CFrame = CFrame.new(0, h - 2.5, z), Color = trussCol, Material = Enum.Material.Metal, CastShadow = false, Parent = folder })
		part({ Name = "TrussTop", Size = V(width, 0.5, 0.6), CFrame = CFrame.new(0, h - 0.4, z), Color = trussCol, Material = Enum.Material.Metal, CastShadow = false, Parent = folder })
	end

	-- баннер школы (ткань)
	local banner = part({
		Name = "Banner",
		Size = V(34, 6, 0.15),
		CFrame = CFrame.new(0, 20, -depth / 2 + 1.1),
		Color = RGB(110, 32, 42),
		Material = Enum.Material.Fabric,
		Parent = folder,
	})
	label(banner, Enum.NormalId.Back, "WOLVES WRESTLING", RGB(226, 190, 90))
	label(banner, Enum.NormalId.Front, "WOLVES WRESTLING", RGB(226, 190, 90))

	-- деревянные трибуны вдоль южной стены: подступенок + сиденье
	local rows = 6
	for row = 0, rows - 1 do
		local y = 1.4 * (row + 1)
		local z = depth / 2 - 26 + row * 3.2
		part({
			Name = "Riser" .. row,
			Size = V(width - 24, y - 0.3, 3.2),
			CFrame = CFrame.new(0, (y - 0.3) / 2, z),
			Color = RGB(52, 52, 56),
			Material = Enum.Material.Metal,
			Parent = folder,
		})
		part({
			Name = "Seat" .. row,
			Size = V(width - 24, 0.3, 1.4),
			CFrame = CFrame.new(0, y - 0.15, z - 0.8),
			Color = RGB(184, 140, 92),
			Material = Enum.Material.WoodPlanks,
			Parent = folder,
		})
	end
end

local function buildLights(folder, width, depth, h)
	-- светильники «хай-бэй»: тёмный корпус, небольшой рассеиватель, свет вниз с тенями
	for i = -2, 2 do
		for j = -1, 1 do
			local pos = V(i * (width / 5), h - 4, j * 30 - 6)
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
			l.Brightness = 0.85
			l.Range = 46
			l.Angle = 95
			l.Shadows = (j == 0) -- тени только от ламп над коврами (дёшево для телефона)
			l.Color = RGB(255, 241, 220)
			l.Parent = diffuser
		end
	end
end

local function setupLighting()
	-- спокойный ровный свет зала: без bloom, без бликов, экспозиция чуть ниже нейтральной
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

function Arena.Build(matCount)
	local folder = Instance.new("Folder")
	folder.Name = "Arena"
	folder.Parent = workspace

	local spacing = Config.Mat.Size + 8
	local width = spacing * matCount + 30
	local depth = 110
	local h = 40

	-- пол (кленовый паркет)
	part({
		Name = "Floor",
		Size = V(width, 2, depth),
		CFrame = CFrame.new(0, -1, 0),
		Color = RGB(198, 160, 112),
		Material = Enum.Material.WoodPlanks,
		Parent = folder,
	})

	local customDecor = workspace:FindFirstChild("GymDecor")
	if not customDecor then
		buildRoom(folder, width, depth, h)
		buildLights(folder, width, depth, h)
	end
	setupLighting()

	local mats = {}
	local schools = {
		{ "WOLVES", RGB(104, 30, 40), RGB(226, 190, 90) },
		{ "TIGERS", RGB(30, 44, 88), RGB(220, 140, 50) },
		{ "EAGLES", RGB(30, 72, 48), RGB(225, 225, 220) },
		{ "RAMS", RGB(46, 46, 50), RGB(200, 60, 50) },
	}
	local startX = -spacing * (matCount - 1) / 2
	for i = 1, matCount do
		local s = schools[(i - 1) % #schools + 1]
		local center = V(startX + (i - 1) * spacing, 0, -8)
		mats[i] = buildMat(folder, center, i, s[1], s[2], s[3])
	end

	-- точка, где появляются зрители
	local spawnPos = CFrame.new(0, 10, depth / 2 - 14)
	return mats, spawnPos
end

return Arena
