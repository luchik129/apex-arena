--!nonstrict
-- ГЕНЕРАТОР ШАБЛОНОВ ПЕРСОНАЖЕЙ — инструмент разработки, в игре не выполняется.
-- Делает R15-риги (HumanoidRootPart + 15 частей с именами R15, Motor6D-суставы, Humanoid с Animator)
-- и сохраняется в assets/rigs/*.rbxmx. Пропорции — из Shared/Rig (решатель поз), суставы — Shared/Body.
--   Wrestler  — шаблон борца: StarterPlayer/StarterCharacter (игроки) и ReplicatedStorage/Rigs (бот)
--   Referee   — судья (клиент клонирует на каждый ковёр)
-- Свою модель из Blender/Studio можно подставить вместо них, если сохранить имена частей и суставов
-- (см. DESIGN.md → «Персонажи»).
return function(Shared, Config)
	local Rig = require(Shared.Rig)
	local Body = require(Shared.Body)
	local Gen = {}
	local V = Vector3.new
	local GROUP = "Wrestler"

	local function newPart(name, size, cf, color, parent)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = true
		p.CollisionGroup = GROUP
		p.Parent = parent
		return p
	end

	local function weld(name, part0, part1, c0)
		local w = Instance.new("Weld")
		w.Name = name
		w.Part0 = part0
		w.Part1 = part1
		w.C0 = c0
		w.C1 = CFrame.new()
		w.Parent = part1
		return w
	end

	-- palette: Skin, Singlet, Trim, Shoe, Headgear, Anklet, Eye, Sleeve, Pant, Collar; skip — детали, которых нет
	local function build(name, palette, skip, extras)
		local C = Config.Character
		local rest = Body.RestLayout()
		local offs = Body.JointOffsets()
		local model = Instance.new("Model")
		model.Name = name

		local hrp = Instance.new("Part")
		hrp.Name = "HumanoidRootPart"
		hrp.Size = C.RootSize
		hrp.CFrame = rest.HumanoidRootPart
		hrp.Transparency = 1
		hrp.Anchored = false
		hrp.CanCollide = true
		hrp.CanTouch = true -- нужен для площадок в лобби (Touched)
		hrp.CanQuery = false
		hrp.RootPriority = 127
		hrp.CollisionGroup = GROUP
		hrp.Parent = model
		model.PrimaryPart = hrp

		local slotOf = {
			Pelvis = "Singlet", Torso = "Singlet", Head = "Skin",
			FootL = "Shoe", FootR = "Shoe",
		}
		local parts = {}
		for _, internal in ipairs(Rig.MainParts) do
			local size = Rig.Dims[Rig.SizeOf[internal]]
			local p = newPart(Body.R15[internal], size, rest[internal], palette[slotOf[internal] or "Skin"], model)
			if Rig.Shape[internal] == "Ball" then
				p.Shape = Enum.PartType.Ball
			end
			-- кость без вида: её рисуют «мышцы» из Rig.Details
			if Rig.Hidden[internal] then
				p.Transparency = 1
				p.CastShadow = false
			end
			parts[internal] = p
		end
		-- суставы: Motor6D внутри дочерней части (как у R15)
		for _, j in ipairs(Body.Joints) do
			local m = Instance.new("Motor6D")
			m.Name = j[1]
			m.Part0 = j[3] and parts[j[3]] or hrp
			m.Part1 = parts[j[2]]
			m.C0 = offs[j[1]].C0
			m.C1 = offs[j[1]].C1
			m.Parent = parts[j[2]]
		end
		-- детали (наушники, лямки синглета, обувь ...) приварены к своей части
		for _, d in ipairs(Rig.Details) do
			if not (skip and skip[d[1]]) then
				local parent = parts[d[2]]
				local p = newPart(d[1], d[3], rest[d[2]] * d[4], palette[d[5]] or palette.Skin, model)
				if d[6] == "Ball" then
					p.Shape = Enum.PartType.Ball
				elseif d[6] == "Cyl" or d[6] == "CylY" then
					p.Shape = Enum.PartType.Cylinder
				end
				p.CastShadow = d[7] == true -- мелочь без тени: дешевле рендер
				p:SetAttribute("Slot", d[5])
				weld("Weld", parent, p, d[4])
			end
		end
		for _, d in ipairs(extras or {}) do
			local parent = parts[d[2]]
			local p = newPart(d[1], d[3], rest[d[2]] * d[4], d[5], model)
			if d[6] then
				p.Material = d[6]
			end
			weld("Weld", parent, p, d[4])
		end

		local hum = Instance.new("Humanoid")
		hum.RigType = Enum.HumanoidRigType.R15
		hum.HipHeight = C.HipHeight
		hum.AutomaticScalingEnabled = false
		hum.WalkSpeed = 0
		hum.UseJumpPower = true
		hum.JumpPower = 0
		hum.AutoRotate = false
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
		hum.MaxHealth = 1e6
		hum.Health = 1e6
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.Parent = model
		local animator = Instance.new("Animator")
		animator.Parent = hum
		return model, parts, hrp
	end

	local function nameTag(head)
		local bb = Instance.new("BillboardGui")
		bb.Name = "NameTag"
		bb.Size = UDim2.fromOffset(180, 44)
		bb.StudsOffset = V(0, 2.6, 0)
		bb.MaxDistance = 60
		bb.AlwaysOnTop = false
		bb.Enabled = false -- включает сервер (в лобби), в матче выключен
		bb.Parent = head
		local n = Instance.new("TextLabel")
		n.Name = "N"
		n.BackgroundTransparency = 1
		n.Size = UDim2.new(1, 0, 0.55, 0)
		n.Font = Enum.Font.GothamBlack
		n.TextScaled = true
		n.TextColor3 = Color3.new(1, 1, 1)
		n.TextStrokeTransparency = 0.5
		n.Text = ""
		n.Parent = bb
		local r = Instance.new("TextLabel")
		r.Name = "R"
		r.BackgroundTransparency = 1
		r.Position = UDim2.new(0, 0, 0.58, 0)
		r.Size = UDim2.new(1, 0, 0.42, 0)
		r.Font = Enum.Font.GothamBold
		r.TextScaled = true
		r.TextColor3 = Color3.fromRGB(200, 200, 200)
		r.TextStrokeTransparency = 0.6
		r.Text = ""
		r.Parent = bb
	end

	function Gen.Wrestler()
		local C = Config.Colors
		local model, parts, hrp = build("Wrestler", {
			Skin = C.Skin[1], Singlet = C.SingletA, Trim = C.TrimA, Shoe = C.Shoe, Headgear = C.Headgear,
			Anklet = C.AnkleA, Eye = Color3.fromRGB(20, 20, 20),
			Sleeve = C.Skin[1], Pant = C.Skin[1], Collar = C.Skin[1],
		})
		nameTag(parts.Head)
		-- «вызвать на схватку» в лобби (у ботов сервер её удаляет, свою клиент прячет)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ChallengePrompt"
		prompt.ActionText = "Challenge"
		prompt.ObjectText = ""
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.Enabled = false
		prompt.Parent = hrp
		return model
	end

	function Gen.Referee()
		local C = Config.Colors
		local skip = { EarL = true, EarR = true, Strap = true, ChinStrap = true, Anklet = true, StrapL = true, StrapR = true }
		local extras = {
			{ "StripeF1", "Torso", V(0.16, 1.58, 1.02), CFrame.new(-0.55, 0, 0), C.RefStripe },
			{ "StripeF2", "Torso", V(0.16, 1.58, 1.02), CFrame.new(0, 0, 0), C.RefStripe },
			{ "StripeF3", "Torso", V(0.16, 1.58, 1.02), CFrame.new(0.55, 0, 0), C.RefStripe },
			{ "StripeP1", "Pelvis", V(0.16, 0.2, 0.92), CFrame.new(-0.4, 0.3, 0), C.RefStripe },
			{ "StripeP2", "Pelvis", V(0.16, 0.2, 0.92), CFrame.new(0.4, 0.3, 0), C.RefStripe },
			-- красный браслет слева, зелёный справа: очки показывает рукой цвета набравшего
			{ "BandL", "LowerArmL", V(0.5, 0.22, 0.5), CFrame.new(0, -0.35, 0), C.AnkleA },
			{ "BandR", "LowerArmR", V(0.5, 0.22, 0.5), CFrame.new(0, -0.35, 0), C.AnkleB },
			{ "Whistle", "Head", V(0.14, 0.14, 0.3), CFrame.new(0.15, -0.42, -0.62), Color3.fromRGB(200, 200, 210), Enum.Material.Metal },
		}
		local model, parts, hrp = build("Referee", {
			Skin = C.Skin[2], Singlet = C.RefShirt, Trim = C.RefStripe, Shoe = C.Shoe, Headgear = C.Skin[2],
			Anklet = C.RefPants, Eye = Color3.fromRGB(20, 20, 20),
			-- рубашка с коротким рукавом, длинные брюки
			Sleeve = C.Skin[2], Pant = C.RefPants, Collar = C.RefShirt,
		}, skip, extras)
		for _, c in ipairs(model:GetChildren()) do
			if c.Name == "ShortL" or c.Name == "ShortR" then
				c.Color = C.RefPants
			elseif c.Name == "DeltL" or c.Name == "DeltR" or c.Name == "Stripe" then
				c.Color = C.RefShirt
			end
		end
		-- рукава рубашки поверх плеча
		for _, side in ipairs({ "L", "R" }) do
			local arm = parts["UpperArm" .. side]
			local sleeve = newPart("Sleeve" .. side, V(0.5, 0.62, 0.62), arm.CFrame * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)), C.RefShirt, model)
			sleeve.Shape = Enum.PartType.Cylinder
			weld("Weld", arm, sleeve, CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)))
		end
		-- судья только визуальный (клиент): корень закреплён, суставы двигает Body
		hrp.Anchored = true
		hrp.CanCollide = false
		hrp.CanTouch = false
		-- табличка над головой (выключена: всё важное показывает интерфейс)
		local bb = Instance.new("BillboardGui")
		bb.Name = "Label"
		bb.Size = UDim2.fromOffset(160, 60)
		bb.StudsOffset = V(0, 3.2, 0)
		bb.AlwaysOnTop = false
		bb.Enabled = false
		bb.Parent = parts.Head
		local tl = Instance.new("TextLabel")
		tl.Name = "Text"
		tl.Size = UDim2.fromScale(1, 1)
		tl.BackgroundTransparency = 1
		tl.Font = Enum.Font.GothamBlack
		tl.TextScaled = true
		tl.TextColor3 = Color3.new(1, 1, 1)
		tl.TextStrokeTransparency = 0.2
		tl.Text = ""
		tl.Parent = bb
		return model
	end

	-- кольца-эффекты (подсказка прохода, пыль от падения): клиент клонирует и анимирует
	function Gen.FX()
		local f = Instance.new("Folder")
		f.Name = "FX"
		local ring = Instance.new("Part")
		ring.Name = "Ring"
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		ring.Material = Enum.Material.SmoothPlastic
		ring.Color = Color3.fromRGB(235, 225, 200)
		ring.Transparency = 0.5
		ring.Size = V(0.05, 2.5, 2.5)
		ring.TopSurface = Enum.SurfaceType.Smooth
		ring.BottomSurface = Enum.SurfaceType.Smooth
		ring.Parent = f
		return f
	end

	return Gen
end
