--!nonstrict
-- Школьный спортзал и ковры (всё строится кодом — никаких ассетов).
local Lighting = game:GetService("Lighting")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))

local Arena = {}

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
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
		Size = Vector3.new(0.04, diameter, diameter),
		CFrame = CFrame.new(center + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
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
	t.Font = font or Enum.Font.GothamBlack
	t.TextColor3 = color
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
		Size = Vector3.new(M.Size, M.Thickness, M.Size),
		CFrame = CFrame.new(center + Vector3.new(0, M.Thickness / 2, 0)),
		Color = matColor,
		Material = Enum.Material.Plastic,
		Parent = model,
	})
	local c = center
	-- граница 28 футов (белая линия)
	disk(model, c, M.CircleDiameter + 0.35, topY + 0.02, Color3.fromRGB(245, 245, 245), "Boundary")
	disk(model, c, M.CircleDiameter, topY + 0.04, matColor, "Inner")
	-- «зона предупреждения» у края — чуть темнее
	disk(model, c, M.CircleDiameter - 0.05, topY + 0.045, matColor:Lerp(Color3.new(0, 0, 0), 0.12), "Warn")
	disk(model, c, M.CircleDiameter - 3.2, topY + 0.05, matColor, "InnerArea")
	-- центральный круг 10 футов
	disk(model, c, M.CenterCircle + 0.3, topY + 0.06, Color3.fromRGB(245, 245, 245), "CenterLine")
	disk(model, c, M.CenterCircle, topY + 0.07, accent, "Center")
	-- стартовые линии: зелёная и красная, 3 фута, в 1 футе друг от друга
	part({
		Name = "StartGreen",
		Size = Vector3.new(3, 0.04, 0.16),
		CFrame = CFrame.new(c + Vector3.new(0, topY + 0.09, -0.5)),
		Color = Color3.fromRGB(30, 170, 60),
		CanCollide = false, CanQuery = false, CanTouch = false,
		Material = Enum.Material.Neon,
		Parent = model,
	})
	part({
		Name = "StartRed",
		Size = Vector3.new(3, 0.04, 0.16),
		CFrame = CFrame.new(c + Vector3.new(0, topY + 0.09, 0.5)),
		Color = Color3.fromRGB(220, 30, 30),
		CanCollide = false, CanQuery = false, CanTouch = false,
		Material = Enum.Material.Neon,
		Parent = model,
	})
	-- логотип школы по углам ковра
	for i, off in ipairs({ Vector3.new(-15.5, 0, -15.5), Vector3.new(15.5, 0, 15.5) }) do
		local logo = part({
			Name = "Logo" .. i,
			Size = Vector3.new(9, 0.02, 3),
			CFrame = CFrame.new(c + off + Vector3.new(0, topY + 0.02, 0)) * CFrame.Angles(0, math.rad(i == 1 and 45 or -135), 0),
			Transparency = 1,
			CanCollide = false, CanQuery = false, CanTouch = false,
			Parent = model,
		})
		label(logo, Enum.NormalId.Top, schoolName, accent)
	end
	-- столик секретаря
	local tbl = part({
		Name = "ScoreTable",
		Size = Vector3.new(10, 3, 2.5),
		CFrame = CFrame.new(c + Vector3.new(0, 1.5, M.Size / 2 + 4)),
		Color = Color3.fromRGB(40, 40, 46),
		Parent = model,
	})
	label(tbl, Enum.NormalId.Front, "MAT " .. index, Color3.fromRGB(255, 255, 255))
	return CFrame.new(c + Vector3.new(0, topY, 0))
end

function Arena.Build(matCount)
	local folder = Instance.new("Folder")
	folder.Name = "Arena"
	folder.Parent = workspace

	local spacing = Config.Mat.Size + 8
	local width = spacing * matCount + 30
	local depth = 110

	-- пол (паркет)
	part({
		Name = "Floor",
		Size = Vector3.new(width, 2, depth),
		CFrame = CFrame.new(0, -1, 0),
		Color = Color3.fromRGB(196, 150, 96),
		Material = Enum.Material.WoodPlanks,
		Parent = folder,
	})
	-- стены
	local wallColor = Color3.fromRGB(225, 222, 212)
	local h = 40
	part({ Name = "WallN", Size = Vector3.new(width, h, 2), CFrame = CFrame.new(0, h / 2, -depth / 2), Color = wallColor, Material = Enum.Material.Concrete, Parent = folder })
	part({ Name = "WallS", Size = Vector3.new(width, h, 2), CFrame = CFrame.new(0, h / 2, depth / 2), Color = wallColor, Material = Enum.Material.Concrete, Parent = folder })
	part({ Name = "WallW", Size = Vector3.new(2, h, depth), CFrame = CFrame.new(-width / 2, h / 2, 0), Color = wallColor, Material = Enum.Material.Concrete, Parent = folder })
	part({ Name = "WallE", Size = Vector3.new(2, h, depth), CFrame = CFrame.new(width / 2, h / 2, 0), Color = wallColor, Material = Enum.Material.Concrete, Parent = folder })
	part({ Name = "Ceiling", Size = Vector3.new(width, 1, depth), CFrame = CFrame.new(0, h + 0.5, 0), Color = Color3.fromRGB(70, 70, 78), Parent = folder })

	-- полоса школьных цветов на стенах
	part({ Name = "StripeN", Size = Vector3.new(width, 3, 0.4), CFrame = CFrame.new(0, 9, -depth / 2 + 1.2), Color = Color3.fromRGB(122, 28, 44), Parent = folder })

	-- баннер
	local banner = part({
		Name = "Banner",
		Size = Vector3.new(60, 8, 0.3),
		CFrame = CFrame.new(0, 24, -depth / 2 + 1.2),
		Color = Color3.fromRGB(122, 28, 44),
		Parent = folder,
	})
	label(banner, Enum.NormalId.Back, "WOLVES WRESTLING", Color3.fromRGB(250, 205, 60))
	label(banner, Enum.NormalId.Front, "WOLVES WRESTLING", Color3.fromRGB(250, 205, 60))

	-- трибуны (ступени) вдоль южной стены
	for row = 0, 5 do
		part({
			Name = "Bleacher" .. row,
			Size = Vector3.new(width - 20, 1.6 * (row + 1), 4),
			CFrame = CFrame.new(0, 0.8 * (row + 1), depth / 2 - 26 + row * 4),
			Color = row % 2 == 0 and Color3.fromRGB(150, 150, 158) or Color3.fromRGB(120, 120, 128),
			Material = Enum.Material.DiamondPlate,
			Parent = folder,
		})
	end

	-- светильники
	for i = -2, 2 do
		for j = -1, 1 do
			local lamp = part({
				Name = "Lamp",
				Size = Vector3.new(6, 0.5, 6),
				CFrame = CFrame.new(i * (width / 5), h - 1, j * 30),
				Color = Color3.fromRGB(255, 250, 235),
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = folder,
			})
			local l = Instance.new("SurfaceLight")
			l.Face = Enum.NormalId.Bottom
			l.Brightness = 1.4
			l.Range = 60
			l.Angle = 120
			l.Color = Color3.fromRGB(255, 246, 228)
			l.Parent = lamp
		end
	end

	Lighting.ClockTime = 14
	Lighting.Brightness = 1.5
	Lighting.Ambient = Color3.fromRGB(110, 106, 100)
	Lighting.OutdoorAmbient = Color3.fromRGB(130, 128, 122)
	Lighting.EnvironmentDiffuseScale = 0.4
	Lighting.EnvironmentSpecularScale = 0.2
	Lighting.GlobalShadows = true

	local mats = {}
	local schools = {
		{ "WOLVES", Color3.fromRGB(122, 28, 44), Color3.fromRGB(250, 205, 60) },
		{ "TIGERS", Color3.fromRGB(26, 46, 110), Color3.fromRGB(245, 140, 30) },
		{ "EAGLES", Color3.fromRGB(28, 90, 52), Color3.fromRGB(240, 240, 240) },
		{ "RAMS", Color3.fromRGB(60, 60, 66), Color3.fromRGB(230, 40, 40) },
	}
	local startX = -spacing * (matCount - 1) / 2
	for i = 1, matCount do
		local s = schools[(i - 1) % #schools + 1]
		local center = Vector3.new(startX + (i - 1) * spacing, 0, -8)
		mats[i] = buildMat(folder, center, i, s[1], s[2], s[3])
	end

	-- точка, где появляются зрители
	local spawnPos = CFrame.new(0, 10, depth / 2 - 14)
	return mats, spawnPos
end

return Arena
