--!nonstrict
-- Тело борца — обычный R15-риг Roblox: HumanoidRootPart + 15 частей с именами R15,
-- соединённых Motor6D (Root, Waist, Neck, LeftShoulder ... RightAnkle), Humanoid с Animator.
-- Шаблоны лежат в ReplicatedStorage/Rigs (Wrestler, Referee) и в StarterPlayer/StarterCharacter.
--
-- Позы по-прежнему считает Rig.Solve (IK рук и ног к сопернику и ковру), а сюда приходят
-- готовые мировые CFrame частей. Body переводит их в Motor6D.Transform — так же, как это
-- делает Animator с анимациями из Studio/Blender. Если для приёма загружена своя анимация
-- (ReplicatedStorage/Animations), клиент отдаёт тело Animator'у и Transform не трогает.
--
-- Внутренние имена частей (Pelvis, Torso, UpperArmL ...) остались от решателя поз;
-- Body.R15 переводит их в имена R15.
local Shared = script.Parent
local Rig = require(Shared:WaitForChild("Rig"))
local Config = require(Shared:WaitForChild("Config"))

local Body = {}

Body.R15 = {
	Pelvis = "LowerTorso",
	Torso = "UpperTorso",
	Head = "Head",
	UpperArmL = "LeftUpperArm",
	LowerArmL = "LeftLowerArm",
	HandL = "LeftHand",
	UpperArmR = "RightUpperArm",
	LowerArmR = "RightLowerArm",
	HandR = "RightHand",
	UpperLegL = "LeftUpperLeg",
	LowerLegL = "LeftLowerLeg",
	FootL = "LeftFoot",
	UpperLegR = "RightUpperLeg",
	LowerLegR = "RightLowerLeg",
	FootR = "RightFoot",
}
Body.Internal = {}
for k, v in pairs(Body.R15) do
	Body.Internal[v] = k
end

-- { имя Motor6D, часть (Part1), родитель (Part0; nil = HumanoidRootPart) } — родители раньше детей
Body.Joints = {
	{ "Root", "Pelvis", nil },
	{ "Waist", "Torso", "Pelvis" },
	{ "Neck", "Head", "Torso" },
	{ "LeftShoulder", "UpperArmL", "Torso" },
	{ "LeftElbow", "LowerArmL", "UpperArmL" },
	{ "LeftWrist", "HandL", "LowerArmL" },
	{ "RightShoulder", "UpperArmR", "Torso" },
	{ "RightElbow", "LowerArmR", "UpperArmR" },
	{ "RightWrist", "HandR", "LowerArmR" },
	{ "LeftHip", "UpperLegL", "Pelvis" },
	{ "LeftKnee", "LowerLegL", "UpperLegL" },
	{ "LeftAnkle", "FootL", "LowerLegL" },
	{ "RightHip", "UpperLegR", "Pelvis" },
	{ "RightKnee", "LowerLegR", "UpperLegR" },
	{ "RightAnkle", "FootR", "LowerLegR" },
}

-- Поза покоя (руки вниз) в координатах рига: пол y = 0, лицом к -Z.
-- Возвращает CFrame частей (внутренние имена + HumanoidRootPart) и точки суставов.
function Body.RestLayout()
	local Ln, D = Rig.Len, Rig.Dims
	local V = Vector3.new
	local cf, pivot = {}, {}
	local ankleY = D.Foot.Y
	local pelvis = CFrame.new(0, ankleY + Ln.LowerLeg + Ln.UpperLeg - Ln.HipY, 0)
	cf.HumanoidRootPart = CFrame.new(0, Config.Character.GroundOffset, 0)
	cf.Pelvis = pelvis
	pivot.Root = pelvis.Position
	local chest = pelvis * CFrame.new(0, Ln.WaistUp, 0)
	cf.Torso = chest * CFrame.new(0, D.Torso.Y / 2, 0)
	pivot.Waist = chest.Position
	local neck = chest * CFrame.new(0, Ln.ChestToNeck, 0)
	cf.Head = neck * CFrame.new(0, Ln.NeckToHead, 0)
	pivot.Neck = neck.Position
	for _, s in ipairs({ { "L", -1, "Left" }, { "R", 1, "Right" } }) do
		local side, sx, R = s[1], s[2], s[3]
		local sh = (chest * CFrame.new(sx * Ln.ShoulderX, Ln.ShoulderY, 0)).Position
		local elbow = sh - V(0, Ln.UpperArm, 0)
		local wrist = elbow - V(0, Ln.LowerArm, 0)
		cf["UpperArm" .. side] = CFrame.new(sh - V(0, Ln.UpperArm / 2, 0))
		cf["LowerArm" .. side] = CFrame.new(elbow - V(0, Ln.LowerArm / 2, 0))
		cf["Hand" .. side] = CFrame.new(wrist - V(0, 0.2, 0))
		pivot[R .. "Shoulder"], pivot[R .. "Elbow"], pivot[R .. "Wrist"] = sh, elbow, wrist
		local hip = (pelvis * CFrame.new(sx * Ln.HipX, Ln.HipY, 0)).Position
		local knee = hip - V(0, Ln.UpperLeg, 0)
		local ankle = knee - V(0, Ln.LowerLeg, 0)
		cf["UpperLeg" .. side] = CFrame.new(hip - V(0, Ln.UpperLeg / 2, 0))
		cf["LowerLeg" .. side] = CFrame.new(knee - V(0, Ln.LowerLeg / 2, 0))
		cf["Foot" .. side] = CFrame.new(ankle) * CFrame.new(0, -0.15, -0.24)
		pivot[R .. "Hip"], pivot[R .. "Knee"], pivot[R .. "Ankle"] = hip, knee, ankle
	end
	return cf, pivot
end

-- C0/C1 сустава в позе покоя: ось сустава совпадает с осями рига (как у R15)
function Body.JointOffsets()
	local cf, pivot = Body.RestLayout()
	local out = {}
	for _, j in ipairs(Body.Joints) do
		local p = CFrame.new(pivot[j[1]])
		local p0 = j[3] and cf[j[3]] or cf.HumanoidRootPart
		out[j[1]] = { C0 = p0:Inverse() * p, C1 = cf[j[2]]:Inverse() * p }
	end
	return out
end

-- Связать модель-риг: части, моторы, все видимые детали
function Body.Bind(model)
	local b = { model = model, hrp = model:FindFirstChild("HumanoidRootPart"), parts = {}, joints = {}, list = {}, xf = {} }
	for internal, r15 in pairs(Body.R15) do
		local p = model:FindFirstChild(r15)
		if p then
			b.parts[internal] = p
		end
	end
	local missing = 0
	for _, j in ipairs(Body.Joints) do
		local p1 = b.parts[j[2]]
		local m = p1 and p1:FindFirstChild(j[1])
		if m and m:IsA("Motor6D") then
			table.insert(b.joints, { motor = m, part = j[2], parent = j[3], c0i = m.C0:Inverse(), c1 = m.C1 })
		else
			missing = missing + 1
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= b.hrp then
			table.insert(b.list, d)
			if not b.parts[d.Name] and not Body.Internal[d.Name] then
				b.parts[d.Name] = d -- детали (наушники, лямки ...) по своим именам
			end
		end
	end
	b.ok = b.hrp ~= nil and missing == 0
	return b
end

-- Поставить тело в позу: solved — мировые CFrame частей (внутренние имена),
-- hrpCF — где сейчас HumanoidRootPart (по умолчанию — его текущий CFrame).
-- Part1 = Part0 * C0 * Transform * C1⁻¹  =>  Transform = C0⁻¹ * Part0⁻¹ * Part1 * C1
function Body.Apply(b, solved, hrpCF)
	if not b.ok then
		return
	end
	hrpCF = hrpCF or b.hrp.CFrame
	for _, j in ipairs(b.joints) do
		local t1 = solved[j.part]
		if t1 then
			local p0 = j.parent and solved[j.parent] or hrpCF
			if p0 then
				local x = j.c0i * p0:Inverse() * t1 * j.c1
				j.motor.Transform = x
				b.xf[j.motor] = x
			end
		end
	end
end

-- Повторить последние Transform (после шага Animator, чтобы он их не сбросил)
function Body.Reapply(b)
	for m, x in pairs(b.xf) do
		m.Transform = x
	end
end

-- Отдать тело Animator'у (своя анимация из Studio/Blender) или вернуть в покой
function Body.Release(b)
	for m in pairs(b.xf) do
		m.Transform = CFrame.new()
	end
	b.xf = {}
end

return Body
