--!nonstrict
-- ГЕНЕРАТОР МИРА — инструмент разработки, в игре не выполняется.
-- Строит лобби и залы и сохраняется (tools/bake.py) в assets/world/*.rbxmx; эти файлы Rojo кладёт
-- в Workspace/World, поэтому весь мир виден и редактируется в Studio без Play.
-- После первой генерации источник правды — .rbxmx (правь в Studio и сохраняй поверх, см. CLAUDE.md).
--
-- Иерархия каждой локации:
--   <Локация>/Structure  пол, стены, потолок, маты на стенах, фермы
--   <Локация>/Stands     трибуны (Riser/Seat) и зрители (модели Fan)
--   <Локация>/Lights     светильники со SpotLight/PointLight
--   <Локация>/Decor      баннеры, флаги, табло, шкафчики, витрина
--   <Локация>/Mats       модели Mat1..N (атрибут MatIndex) — на них завязана логика матча
--   <Локация>/Markers    невидимые точки: SpectatorPoint, LobbySpawn
--   Lobby/Pads           площадки режимов (PadTouch с атрибутом Pad)
--   Lobby/Boards         табло рекордов (атрибут Board, SurfaceGui "Screen" со строками Row1..10)
return function(Config, Locations)
	local Gen = {}
	local V = Vector3.new
	local RGB = Color3.fromRGB

	local VINYL = Enum.Material.Rubber -- ковёр: матовый винил
	local PAD = Enum.Material.Leather -- маты на стенах

	local function folder(name, parent, class)
		local f = Instance.new(class or "Folder")
		f.Name = name
		f.Parent = parent
		return f
	end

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

	-- декоративная деталь: не мешает ни ходьбе, ни лучам камеры, ни касаниям
	local function deco(props)
		props.CanCollide = false
		props.CanQuery = false
		props.CanTouch = false
		return part(props)
	end

	-- плоский диск (цилиндр «на боку»)
	local function disk(parent, center, diameter, y, color, name)
		return deco({
			Name = name or "Disk",
			Shape = Enum.PartType.Cylinder,
			Size = V(0.02, diameter, diameter),
			CFrame = CFrame.new(center + V(0, y, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = VINYL,
			CastShadow = false,
			Parent = parent,
		})
	end

	local function label(parentPart, face, text, color, font)
		local sg = Instance.new("SurfaceGui")
		sg.Name = "Label" .. tostring(face.Name)
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 20
		sg.LightInfluence = 1
		sg.Parent = parentPart
		local t = Instance.new("TextLabel")
		t.Name = "Text"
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

	local function spot(parentPart, face, brightness, range, angle, shadows, color)
		local l = Instance.new("SpotLight")
		l.Face = face
		l.Brightness = brightness
		l.Range = math.min(range, 60)
		l.Angle = angle
		l.Shadows = shadows
		l.Color = color
		l.Parent = parentPart
		return l
	end

	---------------------------------------------------------------------------------------
	-- Ковёр
	---------------------------------------------------------------------------------------
	local function buildMat(parent, center, index, schoolName, matColor, accent)
		local M = Config.Mat
		local model = folder("Mat" .. index, parent, "Model")
		model:SetAttribute("MatIndex", index)
		local topY = M.Thickness
		local base = part({
			Name = "Base",
			Size = V(M.Size, M.Thickness, M.Size),
			CFrame = CFrame.new(center + V(0, M.Thickness / 2, 0)),
			Color = matColor,
			Material = VINYL,
			Parent = model,
		})
		model.PrimaryPart = base
		local white = RGB(232, 230, 224)
		-- граница 28 футов и центральный круг 10 футов — тонкие белые линии
		local lines = folder("Lines", model, "Model")
		disk(lines, center, M.CircleDiameter + 0.34, topY + 0.01, white, "Boundary")
		disk(lines, center, M.CircleDiameter, topY + 0.02, matColor, "Inner")
		disk(lines, center, M.CenterCircle + 0.22, topY + 0.03, white, "CenterLine")
		disk(lines, center, M.CenterCircle, topY + 0.04, matColor, "Center")
		for _, d in ipairs({ { "StartGreen", -0.5, RGB(40, 140, 60) }, { "StartRed", 0.5, RGB(178, 40, 36) } }) do
			deco({
				Name = d[1],
				Size = V(3, 0.02, 0.16),
				CFrame = CFrame.new(center + V(0, topY + 0.05, d[2])),
				Color = d[3],
				Material = VINYL,
				CastShadow = false,
				Parent = lines,
			})
		end
		local logo = deco({
			Name = "Logo",
			Size = V(8, 0.02, 2.4),
			CFrame = CFrame.new(center + V(-15.5, topY + 0.02, -15.5)) * CFrame.Angles(0, math.rad(45), 0),
			Transparency = 1,
			Parent = model,
		})
		label(logo, Enum.NormalId.Top, schoolName, accent:Lerp(matColor, 0.35))
		-- столик секретаря
		local tbl = folder("ScoreTable", model, "Model")
		local tblPos = center + V(0, 0, M.Size / 2 + 4)
		part({ Name = "Top", Size = V(9, 0.25, 2.6), CFrame = CFrame.new(tblPos + V(0, 2.6, 0)), Color = RGB(120, 92, 64),
			Material = Enum.Material.Wood, Parent = tbl })
		local skirt = part({ Name = "Skirt", Size = V(9, 2.3, 0.1), CFrame = CFrame.new(tblPos + V(0, 1.4, -1.25)),
			Color = RGB(40, 42, 50), Material = Enum.Material.Fabric, Parent = tbl })
		label(skirt, Enum.NormalId.Front, "MAT " .. index, RGB(210, 210, 210))
		return model
	end

	---------------------------------------------------------------------------------------
	-- Трибуны, зрители, свет
	---------------------------------------------------------------------------------------
	local SCHOOLS = {
		{ "WOLVES", RGB(104, 30, 40), RGB(226, 190, 90) },
		{ "TIGERS", RGB(30, 44, 88), RGB(220, 140, 50) },
		{ "EAGLES", RGB(30, 72, 48), RGB(225, 225, 220) },
		{ "RAMS", RGB(46, 46, 50), RGB(200, 60, 50) },
		{ "BULLDOGS", RGB(90, 30, 90), RGB(230, 230, 230) },
		{ "HAWKS", RGB(150, 70, 20), RGB(30, 30, 30) },
	}
	local CROWD_COLORS = {
		RGB(104, 30, 40), RGB(30, 44, 88), RGB(30, 72, 48), RGB(150, 150, 154), RGB(60, 60, 64),
		RGB(200, 196, 186), RGB(150, 70, 20), RGB(226, 190, 90), RGB(90, 30, 90), RGB(40, 90, 130),
	}

	local function crowdPerson(parent, cf)
		local fan = folder("Fan", parent, "Model")
		local body = deco({ Name = "Body", Size = V(1.5, 1.7, 0.9), CFrame = cf * CFrame.new(0, 0.85, 0),
			Color = CROWD_COLORS[math.random(#CROWD_COLORS)], Material = Enum.Material.Fabric, CastShadow = false, Parent = fan })
		deco({ Name = "Head", Size = V(0.9, 0.95, 0.9), CFrame = cf * CFrame.new(0, 2.2, 0),
			Color = Config.Colors.Skin[math.random(#Config.Colors.Skin)], CastShadow = false, Parent = fan })
		fan.PrimaryPart = body
	end

	-- блок трибун вдоль оси X (sideSign: +1 — южная стена, -1 — северная)
	local function bleacherBlock(parent, name, O, length, rows, zEdge, sideSign, crowd, budget)
		local block = folder(name, parent, "Model")
		local fans = folder("Fans", block)
		for row = 0, rows - 1 do
			local y = 1.4 * (row + 1)
			local z = zEdge + sideSign * row * 3.2
			part({ Name = "Riser", Size = V(length, y - 0.3, 3.2), CFrame = CFrame.new(O) * CFrame.new(0, (y - 0.3) / 2, z),
				Color = RGB(52, 52, 56), Material = Enum.Material.Metal, Parent = block })
			part({ Name = "Seat", Size = V(length, 0.3, 1.4), CFrame = CFrame.new(O) * CFrame.new(0, y - 0.15, z - sideSign * 0.8),
				Color = RGB(184, 140, 92), Material = Enum.Material.WoodPlanks, Parent = block })
			if crowd > 0 then
				local n = math.floor(length / 2.4)
				for k = 0, n - 1 do
					if budget.left > 0 and math.random() < crowd then
						budget.left = budget.left - 1
						local x = -length / 2 + 1.2 + k * 2.4 + (math.random() - 0.5) * 0.4
						local cf = CFrame.new(O) * CFrame.new(x, y, z - sideSign * 0.5)
							* CFrame.Angles(0, (sideSign > 0) and 0 or math.pi, 0)
						crowdPerson(fans, cf)
					end
				end
			end
		end
	end

	-- подвесные светильники высокого зала
	local function hiBayLights(parent, O, width, depth, h, count, bright)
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
				local lamp = folder("HighBay", parent, "Model")
				deco({ Name = "Housing", Shape = Enum.PartType.Cylinder, Size = V(1.2, 2.6, 2.6),
					CFrame = CFrame.new(pos + V(0, 0.6, 0)) * CFrame.Angles(0, 0, math.rad(90)),
					Color = RGB(60, 62, 66), Material = Enum.Material.Metal, CastShadow = false, Parent = lamp })
				local diffuser = deco({ Name = "Diffuser", Shape = Enum.PartType.Cylinder, Size = V(0.1, 2.2, 2.2),
					CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)),
					Color = RGB(214, 210, 200), CastShadow = false, Parent = lamp })
				-- у цилиндра «на боку» грань Left смотрит вниз; тени — только от средних ламп (дёшево для телефона)
				spot(diffuser, Enum.NormalId.Left, bright, h + 16, 110, j == math.ceil(rowsN / 2), RGB(255, 244, 226))
				lamp.PrimaryPart = diffuser
			end
		end
	end

	-- светильники-панели низкого потолка (борцовский зал)
	local function panelLights(parent, O, width, depth, h, count, bright)
		for i = 1, count do
			local x = (i - (count + 1) / 2) * (width / (count + 0.6))
			for _, z in ipairs({ -depth * 0.22, depth * 0.22 }) do
				local p = deco({ Name = "LightPanel", Size = V(8, 0.2, 3), CFrame = CFrame.new(O + V(x, h - 0.15, z)),
					Color = RGB(214, 214, 210), CastShadow = false, Parent = parent })
				spot(p, Enum.NormalId.Bottom, bright, h + 14, 120, i == math.ceil(count / 2), RGB(246, 248, 255))
			end
		end
	end

	-- финал штата: мягкие прожекторы на ковёр + общий свет над трибунами
	local function arenaSpots(parent, O, matCF, h)
		local c = matCF.Position
		for k = 0, 3 do
			local a = k * math.pi / 2 + math.pi / 4
			local pos = O + V(math.cos(a) * 26, h - 6, math.sin(a) * 26) + V(c.X - O.X, 0, c.Z - O.Z)
			local p = deco({ Name = "Spotlight", Size = V(1.6, 1.6, 2.4), CFrame = CFrame.lookAt(pos, c),
				Color = RGB(40, 40, 44), Material = Enum.Material.Metal, CastShadow = false, Parent = parent })
			spot(p, Enum.NormalId.Front, 3.2, 60, 40, k == 0, RGB(255, 246, 230))
		end
		for _, z in ipairs({ -40, 0, 40 }) do
			for _, x in ipairs({ -45, 45 }) do
				local p = deco({ Name = "HouseLight", Size = V(2, 0.4, 2), CFrame = CFrame.new(O + V(x, h - 2, z)),
					Color = RGB(70, 70, 74), CastShadow = false, Parent = parent })
				local l = Instance.new("PointLight")
				l.Brightness = 1.4
				l.Range = 60
				l.Color = RGB(220, 210, 196)
				l.Parent = p
			end
		end
	end

	-- подвесное табло над ковром (финал)
	local function centerHung(parent, O, h, text, col, txtCol)
		local m = folder("CenterHungBoard", parent, "Model")
		local box = deco({ Name = "Box", Size = V(14, 6, 14), CFrame = CFrame.new(O + V(0, h - 12, 0)),
			Color = col, Material = Enum.Material.Metal, CastShadow = false, Parent = m })
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
			label(box, face, text, txtCol)
		end
		deco({ Name = "Cable", Size = V(0.2, 10, 0.2), CFrame = CFrame.new(O + V(0, h - 4, 0)), Color = RGB(30, 30, 30),
			CastShadow = false, Parent = m })
		m.PrimaryPart = box
	end

	local function marker(parent, name, cf)
		return part({ Name = name, Size = V(2, 1, 2), CFrame = cf, Transparency = 1, CanCollide = false, CanQuery = false,
			CanTouch = false, CastShadow = false, Parent = parent })
	end

	---------------------------------------------------------------------------------------
	-- Зал
	---------------------------------------------------------------------------------------
	function Gen.Location(def, parent)
		local s = def.style
		local O = def.origin
		local root = folder(def.folder, parent)
		root:SetAttribute("LocationId", def.id)
		local structure = folder("Structure", root)
		local stands = (s.bleachers > 0) and folder("Stands", root) or nil
		local lights = folder("Lights", root)
		local decor = folder("Decor", root)
		local matsF = folder("Mats", root)
		local markers = folder("Markers", root)
		local W, D, H = s.width, s.depth, s.height

		local floorCol, floorMat = RGB(198, 160, 112), Enum.Material.WoodPlanks
		if s.floor == "mats" then
			floorCol, floorMat = s.pads, VINYL
		elseif s.floor == "dark" then
			floorCol, floorMat = RGB(48, 48, 52), Enum.Material.Concrete
		end
		part({ Name = "Floor", Size = V(W, 2, D), CFrame = CFrame.new(O + V(0, -1, 0)), Color = floorCol, Material = floorMat, Parent = structure })
		for i, w in ipairs({
			{ V(W, H, 2), V(0, H / 2, -D / 2), "WallNorth" }, { V(W, H, 2), V(0, H / 2, D / 2), "WallSouth" },
			{ V(2, H, D), V(-W / 2, H / 2, 0), "WallWest" }, { V(2, H, D), V(W / 2, H / 2, 0), "WallEast" },
		}) do
			local _ = i
			part({ Name = w[3], Size = w[1], CFrame = CFrame.new(O + w[2]), Color = s.wall, Material = Enum.Material.Concrete, Parent = structure })
		end
		part({ Name = "Ceiling", Size = V(W, 1, D), CFrame = CFrame.new(O + V(0, H + 0.5, 0)),
			Color = (s.floor == "dark") and RGB(28, 28, 32) or RGB(84, 84, 88), Material = Enum.Material.Concrete,
			CastShadow = false, Parent = structure })
		-- маты на стенах
		local padH = (s.floor == "mats") and 6 or 7
		local wallPads = folder("WallPads", structure, "Model")
		part({ Name = "PadNorth", Size = V(W - 4, padH, 0.5), CFrame = CFrame.new(O + V(0, padH / 2, -D / 2 + 1.25)), Color = s.pads, Material = PAD, Parent = wallPads })
		part({ Name = "PadWest", Size = V(0.5, padH, D - 4), CFrame = CFrame.new(O + V(-W / 2 + 1.25, padH / 2, 0)), Color = s.pads, Material = PAD, Parent = wallPads })
		part({ Name = "PadEast", Size = V(0.5, padH, D - 4), CFrame = CFrame.new(O + V(W / 2 - 1.25, padH / 2, 0)), Color = s.pads, Material = PAD, Parent = wallPads })
		if s.floor == "mats" then
			part({ Name = "PadSouth", Size = V(W - 4, padH, 0.5), CFrame = CFrame.new(O + V(0, padH / 2, D / 2 - 1.25)), Color = s.pads, Material = PAD, Parent = wallPads })
		end
		if H > 24 then
			local trussCol = (s.floor == "dark") and RGB(36, 36, 40) or RGB(76, 78, 84)
			local truss = folder("Trusses", structure, "Model")
			for i = -2, 2 do
				deco({ Name = "Truss", Size = V(W, 1.2, 0.6), CFrame = CFrame.new(O + V(0, H - 2.5, i * (D / 5))), Color = trussCol,
					Material = Enum.Material.Metal, CastShadow = false, Parent = truss })
			end
		end

		if s.banner and not s.spot then
			local banner = deco({ Name = "Banner", Size = V(math.min(46, W * 0.4), 6, 0.15),
				CFrame = CFrame.new(O + V(0, math.min(H - 6, 20), -D / 2 + 1.1)), Color = s.bannerColor, Material = Enum.Material.Fabric, Parent = decor })
			label(banner, Enum.NormalId.Back, s.banner, s.bannerText)
			label(banner, Enum.NormalId.Front, s.banner, s.bannerText)
		end
		if s.flags then
			local flags = folder("Flags", decor, "Model")
			for i, sch in ipairs(SCHOOLS) do
				local x = (i - (#SCHOOLS + 1) / 2) * (W / (#SCHOOLS + 1))
				local fl = deco({ Name = "Flag_" .. sch[1], Size = V(6, 9, 0.12), CFrame = CFrame.new(O + V(x, H - 12, D / 2 - 1.2)),
					Color = sch[2], Material = Enum.Material.Fabric, CastShadow = false, Parent = flags })
				label(fl, Enum.NormalId.Front, sch[1], sch[3])
				label(fl, Enum.NormalId.Back, sch[1], sch[3])
			end
		end

		local budget = { left = math.floor(320 * (s.crowd or 0) + 0.5) }
		if s.bleachers > 0 then
			local rows = s.bleachers
			bleacherBlock(stands, "BleachersSouth", O, W - 24, rows, D / 2 - 6 - (rows - 1) * 3.2, 1, s.crowd or 0, budget)
			if s.spot or (s.crowd or 0) >= 0.5 then
				local r2 = math.max(3, rows - 3)
				bleacherBlock(stands, "BleachersNorth", O, W - 24, r2, -D / 2 + 6 + (r2 - 1) * 3.2, -1, s.crowd or 0, budget)
			end
		end

		if s.floor == "mats" then
			panelLights(lights, O, W, D, H, s.lamps, s.lampBright)
		else
			hiBayLights(lights, O, W, D, H, s.lamps, s.lampBright)
		end

		local spacing = Config.Mat.Size + 8
		local n = def.mats or 1
		local startX = -spacing * (n - 1) / 2
		local zMat = (n > 1 or not s.spot) and -4 or 0
		local first
		for i = 1, n do
			local sch = SCHOOLS[((def.schoolOffset or 0) + i - 1) % #SCHOOLS + 1]
			local m = buildMat(matsF, O + V(startX + (i - 1) * spacing, 0, zMat), i, sch[1], sch[2], sch[3])
			first = first or m
		end
		if s.spot then
			local top = first.PrimaryPart.CFrame * CFrame.new(0, Config.Mat.Thickness / 2, 0)
			arenaSpots(lights, O, top, H)
			centerHung(decor, top.Position - V(0, top.Position.Y, 0), H, s.banner or "", s.bannerColor, s.bannerText)
		end

		local specY = (s.bleachers > 0) and (1.4 * s.bleachers + 3) or 3
		marker(markers, "SpectatorPoint", CFrame.lookAt(O + V(0, specY, D / 2 - 8), O + V(0, 2, 0)))
		return root
	end

	---------------------------------------------------------------------------------------
	-- Лобби
	---------------------------------------------------------------------------------------
	local function board(parent, key, cf, size, title, accent)
		local m = folder("Board_" .. key, parent, "Model")
		local p = part({ Name = "Panel", Size = size, CFrame = cf, Color = RGB(22, 24, 30), Parent = m })
		p:SetAttribute("Board", key)
		m.PrimaryPart = p
		local sg = Instance.new("SurfaceGui")
		sg.Name = "Screen"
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
			row.Text = (i == 1) and "—" or ""
			row.Parent = list
		end
	end

	local function modePad(parent, key, center, color, title, sub)
		local m = folder("Pad_" .. key, parent, "Model")
		local base = part({ Name = "Base", Shape = Enum.PartType.Cylinder, Size = V(0.4, 11, 11),
			CFrame = CFrame.new(center + V(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = RGB(40, 40, 46), Parent = m })
		deco({ Name = "Ring", Shape = Enum.PartType.Cylinder, Size = V(0.42, 9.6, 9.6),
			CFrame = CFrame.new(center + V(0, 0.21, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = color, Parent = m })
		deco({ Name = "Inner", Shape = Enum.PartType.Cylinder, Size = V(0.44, 8.4, 8.4),
			CFrame = CFrame.new(center + V(0, 0.22, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = RGB(46, 46, 52), Parent = m })
		-- зона касания (невидимая, чуть выше пола): встал — выбрал режим
		local touch = part({ Name = "PadTouch", Size = V(8, 3, 8), CFrame = CFrame.new(center + V(0, 1.6, 0)),
			Transparency = 1, CanCollide = false, CanTouch = true, CanQuery = false, CastShadow = false, Parent = m })
		touch:SetAttribute("Pad", key)
		local sign = part({ Name = "Sign", Size = V(10, 3, 0.3), CFrame = CFrame.new(center + V(0, 9, -5.5)),
			Color = RGB(22, 24, 30), Parent = m })
		label(sign, Enum.NormalId.Front, title, color, Enum.Font.GothamBlack)
		local subSign = deco({ Name = "SubSign", Size = V(10, 1.1, 0.3), CFrame = CFrame.new(center + V(0, 6.9, -5.5)),
			Transparency = 1, Parent = m })
		label(subSign, Enum.NormalId.Front, sub, RGB(200, 200, 206))
		for _, x in ipairs({ -4.4, 4.4 }) do
			part({ Name = "SignPost", Size = V(0.4, 7.6, 0.4), CFrame = CFrame.new(center + V(x, 3.8, -5.5)), Color = RGB(60, 62, 66),
				Material = Enum.Material.Metal, Parent = m })
		end
		m.PrimaryPart = base
	end

	---------------------------------------------------------------------------------------
	-- Лобби: разминка, трибуны, маты на стенах, двери, весы, баннеры, дорожки к площадкам
	---------------------------------------------------------------------------------------
	local MAROON, WOOD = RGB(110, 32, 42), RGB(186, 146, 100)

	-- маты на стенах (как в настоящем зале): низ стены до 6 студов, с разрывами под двери
	local function wallPadRun(parent, a, b, inward, color)
		local d = b - a
		local len = d.Magnitude
		if len < 1 then
			return
		end
		local mid = (a + b) / 2 + inward * 0.35
		deco({ Name = "WallPad", Size = V(len, 6, 0.5), CFrame = CFrame.lookAt(mid + V(0, 3.1, 0), mid + V(0, 3.1, 0) + inward),
			Color = color, Material = PAD, CastShadow = false, Parent = parent })
	end

	-- cf: на внутренней грани стены, -Z смотрит в зал
	local function door(parent, cf, label_)
		local m = folder("Doors", parent, "Model")
		local frame = deco({ Name = "Frame", Size = V(9, 9.4, 0.6), CFrame = cf * CFrame.new(0, 4.7, 0), Color = RGB(48, 50, 56),
			Material = Enum.Material.Metal, Parent = m })
		for _, x in ipairs({ -2.1, 2.1 }) do
			deco({ Name = "Leaf", Size = V(4, 8.6, 0.3), CFrame = cf * CFrame.new(x, 4.3, -0.3), Color = RGB(150, 40, 48),
				Material = Enum.Material.Metal, Parent = m })
			deco({ Name = "Window", Size = V(1.2, 2.6, 0.32), CFrame = cf * CFrame.new(x, 6.2, -0.32), Color = RGB(190, 210, 220),
				Material = Enum.Material.Glass, Transparency = 0.3, CastShadow = false, Parent = m })
			deco({ Name = "PushBar", Size = V(3.2, 0.25, 0.25), CFrame = cf * CFrame.new(x, 3.6, -0.55), Color = RGB(190, 190, 196),
				Material = Enum.Material.Metal, CastShadow = false, Parent = m })
		end
		local sign = deco({ Name = "ExitSign", Size = V(3, 1, 0.4), CFrame = cf * CFrame.new(0, 10.2, -0.3), Color = RGB(30, 30, 34), Parent = m })
		label(sign, Enum.NormalId.Front, label_ or "EXIT", RGB(230, 70, 60), Enum.Font.GothamBlack)
		m.PrimaryPart = frame
	end

	-- разминочный ковёр с манекенами, матами и канатом
	local function warmup(parent, center)
		local m = folder("WarmUp", parent, "Model")
		local base = part({ Name = "WarmUpMat", Size = V(28, 0.3, 22), CFrame = CFrame.new(center + V(0, 0.15, 0)), Color = RGB(38, 60, 104),
			Material = VINYL, Parent = m })
		disk(m, center, 14, 0.31, RGB(232, 230, 224), "Circle")
		disk(m, center, 13.4, 0.32, RGB(38, 60, 104), "CircleFill")
		local t = deco({ Name = "Title", Size = V(14, 0.02, 3), CFrame = CFrame.new(center + V(0, 0.34, 9)), Transparency = 1, Parent = m })
		label(t, Enum.NormalId.Top, "WARM UP", RGB(232, 230, 224), Enum.Font.GothamBlack)
		-- манекены для отработки (в них можно упереться)
		for i, x in ipairs({ -9, -5 }) do
			local cf = CFrame.new(center + V(x, 0.3, -7))
			part({ Name = "Dummy" .. i, Shape = Enum.PartType.Cylinder, Size = V(5.2, 1.7, 1.7), CFrame = cf * CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Color = RGB(150, 112, 70), Material = Enum.Material.Leather, Parent = m })
			deco({ Name = "Band", Shape = Enum.PartType.Cylinder, Size = V(0.4, 1.76, 1.76), CFrame = cf * CFrame.new(0, 3.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Color = RGB(30, 30, 34), Material = Enum.Material.Fabric, Parent = m })
		end
		-- стопка матов
		for k = 0, 2 do
			part({ Name = "CrashPad", Size = V(6, 0.9, 4), CFrame = CFrame.new(center + V(10, 0.75 + k * 0.92, -7)) * CFrame.Angles(0, math.rad(k * 7 - 7), 0),
				Color = (k % 2 == 0) and RGB(110, 32, 42) or RGB(38, 60, 104), Material = PAD, Parent = m })
		end
		-- канат для лазания с балки
		deco({ Name = "Rope", Shape = Enum.PartType.Cylinder, Size = V(29, 0.4, 0.4), CFrame = CFrame.new(center + V(10, 15.5, 6)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = RGB(196, 170, 120), Material = Enum.Material.Fabric, Parent = m })
		deco({ Name = "RopeKnot", Shape = Enum.PartType.Ball, Size = V(0.8, 0.8, 0.8), CFrame = CFrame.new(center + V(10, 1.3, 6)),
			Color = RGB(196, 170, 120), Material = Enum.Material.Fabric, Parent = m })
		m.PrimaryPart = base
	end

	-- раскладные трибуны вдоль стены: ступени, на которые можно забраться
	local function lobbyBleachers(parent, center, length, rows, facing)
		local m = folder("Bleachers", parent, "Model")
		local first
		for i = 1, rows do
			local h = 1.1 * i
			local cf = center * CFrame.new(0, h / 2, -(i - 1) * 2.4 * facing)
			local r = part({ Name = "Riser", Size = V(length, h, 2.4), CFrame = cf, Color = WOOD, Material = Enum.Material.WoodPlanks, Parent = m })
			deco({ Name = "Edge", Size = V(length, 0.12, 0.3), CFrame = cf * CFrame.new(0, h / 2 + 0.02, 1.05 * facing), Color = RGB(214, 196, 150),
				CastShadow = false, Parent = m })
			first = first or r
		end
		for _, x in ipairs({ -length / 2 - 0.2, length / 2 + 0.2 }) do
			deco({ Name = "Rail", Size = V(0.25, 1.1 * rows + 3, 0.25), CFrame = center * CFrame.new(x, (1.1 * rows + 3) / 2, -(rows - 1) * 1.2 * facing),
				Color = RGB(90, 92, 98), Material = Enum.Material.Metal, Parent = m })
		end
		m.PrimaryPart = first
	end

	-- весы для взвешивания: платформа, стойка, табло
	local function scale(parent, cf)
		local m = folder("WeighIn", parent, "Model")
		local base = part({ Name = "Platform", Size = V(3, 0.4, 3), CFrame = cf * CFrame.new(0, 0.2, 0), Color = RGB(70, 72, 78), Material = Enum.Material.Metal, Parent = m })
		part({ Name = "Column", Size = V(0.4, 5, 0.4), CFrame = cf * CFrame.new(0, 2.7, 1.3), Color = RGB(160, 162, 168), Material = Enum.Material.Metal, Parent = m })
		local head = deco({ Name = "Display", Size = V(2, 1.1, 0.4), CFrame = cf * CFrame.new(0, 5.5, 1.3), Color = RGB(24, 26, 30), Parent = m })
		label(head, Enum.NormalId.Front, "152 LB", RGB(140, 220, 150), Enum.Font.Code)
		local sign = deco({ Name = "Sign", Size = V(6, 1.4, 0.3), CFrame = cf * CFrame.new(0, 7.6, 1.6), Color = MAROON, Parent = m })
		label(sign, Enum.NormalId.Front, "WEIGH-IN", RGB(240, 240, 240), Enum.Font.GothamBlack)
		m.PrimaryPart = base
	end

	-- баннер чемпионов, висит на стене
	local function champBanner(parent, cf, title, sub, color)
		local m = folder("Banner", parent, "Model")
		local b = deco({ Name = "Cloth", Size = V(7, 9, 0.2), CFrame = cf, Color = color, Material = Enum.Material.Fabric, CastShadow = false, Parent = m })
		local t = deco({ Name = "Title", Size = V(6.4, 3, 0.22), CFrame = cf * CFrame.new(0, 1.8, 0), Transparency = 1, Parent = m })
		label(t, Enum.NormalId.Front, title, RGB(240, 216, 120), Enum.Font.GothamBlack)
		local u = deco({ Name = "Sub", Size = V(6.4, 3.4, 0.22), CFrame = cf * CFrame.new(0, -1.6, 0), Transparency = 1, Parent = m })
		label(u, Enum.NormalId.Front, sub, RGB(235, 235, 235), Enum.Font.GothamBold)
		deco({ Name = "Rod", Shape = Enum.PartType.Cylinder, Size = V(7.6, 0.3, 0.3), CFrame = cf * CFrame.new(0, 4.6, 0), Color = RGB(200, 170, 80),
			Material = Enum.Material.Metal, CastShadow = false, Parent = m })
		m.PrimaryPart = b
	end

	-- дорожка на полу от точки появления к площадке (цвет площадки)
	local function guide(parent, from, to, color)
		local a, b = V(from.X, 0.035, from.Z), V(to.X, 0.035, to.Z) -- над логотипом на полу
		local d = b - a
		local len = d.Magnitude - 6.5 -- до края площадки
		if len < 2 then
			return
		end
		local mid = a + d.Unit * (len / 2)
		deco({ Name = "Guide", Size = V(1, 0.02, len), CFrame = CFrame.lookAt(mid, mid + d), Color = color, CastShadow = false, Parent = parent })
	end

	local function lobbyExtras(root, structure, decor, lights, O, W, H, D)
		local extras = folder("Extras", decor)
		-- маты на стенах (разрывы под двери: юг x = -4.5..4.5, запад z = 3.5..12.5)
		local pads = folder("WallPads", extras)
		local n, s_, w_, e_ = -D / 2 + 1, D / 2 - 1, -W / 2 + 1, W / 2 - 1
		wallPadRun(pads, O + V(w_, 0, n), O + V(e_, 0, n), V(0, 0, 1), MAROON)
		wallPadRun(pads, O + V(w_, 0, s_), O + V(-4.6, 0, s_), V(0, 0, -1), MAROON)
		wallPadRun(pads, O + V(4.6, 0, s_), O + V(e_, 0, s_), V(0, 0, -1), MAROON)
		wallPadRun(pads, O + V(w_, 0, n), O + V(w_, 0, 3.4), V(1, 0, 0), MAROON)
		wallPadRun(pads, O + V(w_, 0, 12.6), O + V(w_, 0, s_), V(1, 0, 0), MAROON)
		wallPadRun(pads, O + V(e_, 0, n), O + V(e_, 0, s_), V(-1, 0, 0), MAROON)
		-- двери: главный вход за спиной у точки появления и боковая
		door(extras, CFrame.lookAt(O + V(0, 0, s_), O + V(0, 0, s_ - 1)), "EXIT")
		door(extras, CFrame.lookAt(O + V(w_, 0, 8), O + V(w_ + 1, 0, 8)), "LOCKER ROOM")
		-- разминка (юго-запад) и трибуны (юго-восток, лицом к центру)
		warmup(extras, O + V(-42, 0, 30))
		lobbyBleachers(extras, CFrame.new(O + V(40, 0, 42.8)), 36, 4, -1)
		-- весы у раздевалок
		scale(extras, CFrame.new(O + V(W / 2 - 10, 0, 16)) * CFrame.Angles(0, math.rad(90), 0))
		-- баннеры чемпионов на восточной стене, над шкафчиками
		local years = { { "STATE CHAMPS", "2019" }, { "STATE CHAMPS", "2021" }, { "DISTRICT", "2023" }, { "STATE CHAMPS", "2024" } }
		for i, y in ipairs(years) do
			champBanner(extras, CFrame.new(O + V(W / 2 - 1.3, 16, -40 + (i - 1) * 10)) * CFrame.Angles(0, math.rad(90), 0), y[1], y[2],
				(i % 2 == 1) and MAROON or RGB(28, 30, 36))
		end
		-- дорожки к площадкам
		local guides = folder("Guides", extras)
		local from = O + V(0, 0, 24)
		guide(guides, from, O + V(-30, 0, -14), RGB(226, 186, 80))
		guide(guides, from, O + V(0, 0, -14), RGB(96, 150, 220))
		guide(guides, from, O + V(30, 0, -14), RGB(110, 200, 130))
		-- свет над разминкой и трибунами: мягкие споты на балках
		for _, c in ipairs({ O + V(-42, H - 3, 30), O + V(40, H - 3, 38) }) do
			local p = deco({ Name = "Fixture", Size = V(5, 0.4, 2), CFrame = CFrame.new(c), Color = RGB(214, 214, 210), CastShadow = false, Parent = lights })
			spot(p, Enum.NormalId.Bottom, 1.2, H + 6, 100, false, RGB(255, 246, 232))
		end
	end

	function Gen.Lobby(def, parent)
		local O = def.origin
		local W, H, D = def.size.X, def.size.Y, def.size.Z
		local root = folder(def.folder, parent)
		root:SetAttribute("LocationId", def.id)
		local structure = folder("Structure", root)
		local lights = folder("Lights", root)
		local decor = folder("Decor", root)
		local pads = folder("Pads", root)
		local boards = folder("Boards", root)
		local markers = folder("Markers", root)

		part({ Name = "Floor", Size = V(W, 2, D), CFrame = CFrame.new(O + V(0, -1, 0)), Color = RGB(206, 172, 126), Material = Enum.Material.WoodPlanks, Parent = structure })
		local floorLogo = folder("FloorLogo", decor, "Model")
		disk(floorLogo, O + V(0, 0, 6), 30, 0.01, RGB(110, 32, 42), "Ring")
		disk(floorLogo, O + V(0, 0, 6), 26, 0.02, RGB(206, 172, 126), "Fill")
		local logo = deco({ Name = "Text", Size = V(22, 0.02, 6), CFrame = CFrame.new(O + V(0, 0.03, 6)), Transparency = 1, Parent = floorLogo })
		label(logo, Enum.NormalId.Top, "FOLKSTYLE", RGB(110, 32, 42), Enum.Font.GothamBlack)

		for _, w in ipairs({
			{ V(W, H, 2), V(0, H / 2, -D / 2), "WallNorth" }, { V(W, H, 2), V(0, H / 2, D / 2), "WallSouth" },
			{ V(2, H, D), V(-W / 2, H / 2, 0), "WallWest" }, { V(2, H, D), V(W / 2, H / 2, 0), "WallEast" },
		}) do
			part({ Name = w[3], Size = w[1], CFrame = CFrame.new(O + w[2]), Color = RGB(158, 128, 110), Material = Enum.Material.Brick, Parent = structure })
		end
		part({ Name = "Ceiling", Size = V(W, 1, D), CFrame = CFrame.new(O + V(0, H + 0.5, 0)), Color = RGB(90, 90, 94),
			Material = Enum.Material.Concrete, CastShadow = false, Parent = structure })
		deco({ Name = "SchoolStripe", Size = V(W - 4, 1.6, 0.3), CFrame = CFrame.new(O + V(0, 4.5, -D / 2 + 1.1)), Color = RGB(110, 32, 42), Parent = decor })
		hiBayLights(lights, O, W, D, H, 10, 2.0)

		local lockers = folder("Lockers", decor, "Model")
		for i = 0, 15 do
			part({ Name = "Locker", Size = V(1.6, 7, 2.1), CFrame = CFrame.new(O + V(W / 2 - 1.9, 3.5, -D / 2 + 14 + i * 2.2)),
				Color = (i % 2 == 0) and RGB(110, 32, 42) or RGB(98, 28, 38), Material = Enum.Material.Metal, Parent = lockers })
		end
		local benches = folder("Benches", decor, "Model")
		for i = 0, 2 do
			part({ Name = "Bench", Size = V(2, 1.6, 12), CFrame = CFrame.new(O + V(W / 2 - 8, 0.8, -D / 2 + 22 + i * 14)),
				Color = RGB(150, 112, 74), Material = Enum.Material.Wood, Parent = benches })
		end

		local case = folder("TrophyCase", decor, "Model")
		local caseCF = CFrame.new(O + V(-W / 2 + 4, 0, 26))
		local caseBase = part({ Name = "Cabinet", Size = V(4, 3, 16), CFrame = caseCF * CFrame.new(0, 1.5, 0), Color = RGB(90, 62, 40), Material = Enum.Material.Wood, Parent = case })
		part({ Name = "Glass", Size = V(4, 6, 16), CFrame = caseCF * CFrame.new(0, 6, 0), Color = RGB(200, 220, 230),
			Transparency = 0.8, Material = Enum.Material.Glass, CastShadow = false, Parent = case })
		for i = -3, 3 do
			deco({ Name = "Cup", Shape = Enum.PartType.Cylinder, Size = V(1.4, 1.1, 1.1),
				CFrame = caseCF * CFrame.new(0, 4.6 + (i % 2) * 0.4, i * 2) * CFrame.Angles(0, 0, math.rad(90)), Color = RGB(196, 160, 70),
				Material = Enum.Material.Metal, Parent = case })
			deco({ Name = "CupBase", Size = V(1, 0.8, 1), CFrame = caseCF * CFrame.new(0, 3.4, i * 2), Color = RGB(40, 30, 24),
				Material = Enum.Material.Wood, Parent = case })
		end
		local caseSign = deco({ Name = "Sign", Size = V(0.3, 1.6, 12), CFrame = caseCF * CFrame.new(1.8, 9.8, 0), Color = RGB(22, 24, 30), Parent = case })
		label(caseSign, Enum.NormalId.Right, "STATE CHAMPIONS", RGB(226, 190, 90), Enum.Font.GothamBlack)
		case.PrimaryPart = caseBase

		modePad(pads, "ranked", O + V(-30, 0, -14), RGB(226, 186, 80), "RANKED 1v1", "vs a real wrestler · rating")
		modePad(pads, "bot", O + V(0, 0, -14), RGB(96, 150, 220), "PRACTICE", "vs bot · easy / med / hard")
		modePad(pads, "tutorial", O + V(30, 0, -14), RGB(110, 200, 130), "TUTORIAL", "learn in 3 minutes")

		board(boards, "rating", CFrame.new(O + V(-36, 14, -D / 2 + 1.3)), V(22, 13, 0.4), "TOP RATING", RGB(226, 186, 80))
		board(boards, "wins", CFrame.new(O + V(0, 14, -D / 2 + 1.3)), V(22, 13, 0.4), "MOST WINS", RGB(110, 170, 220))
		board(boards, "pins", CFrame.new(O + V(36, 14, -D / 2 + 1.3)), V(22, 13, 0.4), "MOST PINS", RGB(230, 120, 90))
		board(boards, "server", CFrame.new(O + V(-W / 2 + 1.3, 10, -14)) * CFrame.Angles(0, math.rad(90), 0), V(24, 12, 0.4), "IN THIS GYM", RGB(150, 200, 150))
		board(boards, "live", CFrame.new(O + V(-W / 2 + 1.3, 10, -40)) * CFrame.Angles(0, math.rad(90), 0), V(20, 10, 0.4), "LIVE MATCHES", RGB(220, 90, 80))

		lobbyExtras(root, structure, decor, lights, O, W, H, D)

		-- точка появления: смотрит на площадки
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "LobbySpawn"
		spawn.Anchored = true
		spawn.Neutral = true
		spawn.Size = V(12, 1, 12)
		spawn.CFrame = CFrame.lookAt(O + V(0, -0.45, 30), O + V(0, -0.45, 0))
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.CanQuery = false
		spawn.CastShadow = false
		spawn.Duration = 0
		spawn.Parent = markers
		return root
	end

	function Gen.All(parent)
		local world = folder("World", parent)
		for _, def in ipairs(Locations.List) do
			if def.style then
				Gen.Location(def, world)
			else
				Gen.Lobby(def, world)
			end
		end
		return world
	end

	return Gen
end
