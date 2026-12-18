--!nonstrict
-- Блочный риг борца.
-- Тело — это набор простых блоков (никаких R6/R15). Каждый кадр мы считаем положение
-- всех блоков сами: таз и корпус — прямой кинематикой, руки и ноги — двухзвенной IK
-- (обратной кинематикой) к целевым точкам. Поэтому ступни стоят на ковре, а руки
-- хватают ровно то место соперника, куда указывает анимация (под колено, за шею и т.д.).
--
-- Координаты поз: (x, y, f) — x вправо, y вверх, f ВПЕРЁД (в Roblox «вперёд» = -Z,
-- поэтому при расчёте f переворачиваем).
--
-- Чтобы потом поставить своего персонажа: достаточно сделать модель с частями тех же
-- имён (Pelvis, Torso, Head, UpperArmL ...). Rig.Build можно заменить клонированием
-- своей модели — расчёт поз от вида не зависит.

local Rig = {}

local rad = math.rad

Rig.Dims = {
	Pelvis = Vector3.new(1.5, 0.75, 0.9),
	Torso = Vector3.new(1.75, 1.6, 1.0),
	Head = Vector3.new(1.05, 1.15, 1.1),
	UpperArm = Vector3.new(0.52, 1.1, 0.52),
	LowerArm = Vector3.new(0.46, 1.0, 0.46),
	Hand = Vector3.new(0.48, 0.44, 0.5),
	UpperLeg = Vector3.new(0.66, 1.35, 0.66),
	LowerLeg = Vector3.new(0.56, 1.3, 0.56),
	Foot = Vector3.new(0.58, 0.3, 1.02),
}

Rig.Len = {
	UpperArm = 1.1,
	LowerArm = 1.0,
	UpperLeg = 1.35,
	LowerLeg = 1.3,
	WaistUp = 0.3, -- от центра таза до поясницы
	ChestToNeck = 1.6,
	NeckToHead = 0.6,
	ShoulderX = 1.0,
	ShoulderY = 1.3,
	HipX = 0.42,
	HipY = -0.2,
}

-- (x, y, f) -> локальные координаты Roblox
local function L(v)
	return Vector3.new(v.X, v.Y, -v.Z)
end
Rig.L = L

-- поворот из «углов позы» в градусах: x = наклон вперёд, y = поворот влево, z = крен вправо
local function rotYPR(v)
	return CFrame.Angles(0, rad(v.Y), 0) * CFrame.Angles(-rad(v.X), 0, 0) * CFrame.Angles(0, 0, -rad(v.Z))
end
Rig.RotYPR = rotYPR

local function anyPerp(v)
	local a = math.abs(v.Y) < 0.9 and Vector3.new(0, 1, 0) or Vector3.new(1, 0, 0)
	return v:Cross(a).Unit
end

-- Блок, у которого ось Y идёт вдоль кости (вверх = к родительскому суставу),
-- а «лицо» (-Z) смотрит по направлению front.
local function frameUp(center, up, front)
	up = up.Unit
	local f = front - up * front:Dot(up)
	if f.Magnitude < 1e-4 then
		f = anyPerp(up)
	end
	f = f.Unit
	local back = -f
	local right = up:Cross(back)
	return CFrame.fromMatrix(center, right, up, back)
end
Rig.FrameUp = frameUp

-- Двухзвенная IK. Возвращает точку сгиба (колено/локоть) и реальный конец (лодыжка/запястье).
local function solve2(a, target, l1, l2, pole)
	local d = target - a
	local dist = d.Magnitude
	local dir
	if dist < 1e-4 then
		dir = Vector3.new(0, -1, 0)
		dist = 1e-4
	else
		dir = d / dist
	end
	local dc = math.clamp(dist, math.abs(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
	local cosA = (l1 * l1 + dc * dc - l2 * l2) / (2 * l1 * dc)
	local angA = math.acos(math.clamp(cosA, -1, 1))
	local pp = pole - dir * pole:Dot(dir)
	if pp.Magnitude < 1e-4 then
		pp = anyPerp(dir)
	end
	pp = pp.Unit
	local u = dir * math.cos(angA) + pp * math.sin(angA)
	local mid = a + u * l1
	local endp = a + dir * dc
	return mid, endp
end
Rig.Solve2 = solve2

-- Список основных частей (порядок важен для BulkMoveTo)
Rig.MainParts = {
	"Pelvis", "Torso", "Head",
	"UpperArmL", "LowerArmL", "HandL",
	"UpperArmR", "LowerArmR", "HandR",
	"UpperLegL", "LowerLegL", "FootL",
	"UpperLegR", "LowerLegR", "FootR",
}

-- Декоративные детали: {имя, родитель, размер, смещение от родителя, цветовой слот}
Rig.Details = {
	{ "EarL", "Head", Vector3.new(0.16, 0.62, 0.62), CFrame.new(-0.58, -0.02, 0.02), "Headgear" },
	{ "EarR", "Head", Vector3.new(0.16, 0.62, 0.62), CFrame.new(0.58, -0.02, 0.02), "Headgear" },
	{ "Strap", "Head", Vector3.new(1.12, 0.14, 0.2), CFrame.new(0, 0.6, 0.05), "Headgear" },
	{ "ChinStrap", "Head", Vector3.new(0.9, 0.12, 0.14), CFrame.new(0, -0.5, -0.44), "Headgear" },
	{ "EyeL", "Head", Vector3.new(0.14, 0.16, 0.05), CFrame.new(-0.22, 0.08, -0.555), "Eye" },
	{ "EyeR", "Head", Vector3.new(0.14, 0.16, 0.05), CFrame.new(0.22, 0.08, -0.555), "Eye" },
	{ "Hair", "Head", Vector3.new(1.08, 0.22, 1.12), CFrame.new(0, 0.5, 0.02), "Hair" },
	{ "Chest", "Torso", Vector3.new(1.79, 0.55, 1.04), CFrame.new(0, 0.55, 0), "Skin" },
	{ "StrapL", "Torso", Vector3.new(0.32, 0.6, 1.06), CFrame.new(-0.55, 0.52, 0), "Singlet" },
	{ "StrapR", "Torso", Vector3.new(0.32, 0.6, 1.06), CFrame.new(0.55, 0.52, 0), "Singlet" },
	{ "Stripe", "Torso", Vector3.new(1.8, 0.14, 1.05), CFrame.new(0, -0.1, 0), "Trim" },
	{ "ShortL", "UpperLegL", Vector3.new(0.7, 0.55, 0.7), CFrame.new(0, 0.42, 0), "Singlet" },
	{ "ShortR", "UpperLegR", Vector3.new(0.7, 0.55, 0.7), CFrame.new(0, 0.42, 0), "Singlet" },
	{ "ShoeTopL", "LowerLegL", Vector3.new(0.6, 0.42, 0.6), CFrame.new(0, -0.45, 0), "Shoe" },
	{ "ShoeTopR", "LowerLegR", Vector3.new(0.6, 0.42, 0.6), CFrame.new(0, -0.45, 0), "Shoe" },
	{ "Anklet", "LowerLegR", Vector3.new(0.64, 0.16, 0.64), CFrame.new(0, -0.18, 0), "Anklet" },
}

local SIZE_OF = {
	Pelvis = "Pelvis", Torso = "Torso", Head = "Head",
	UpperArmL = "UpperArm", UpperArmR = "UpperArm",
	LowerArmL = "LowerArm", LowerArmR = "LowerArm",
	HandL = "Hand", HandR = "Hand",
	UpperLegL = "UpperLeg", UpperLegR = "UpperLeg",
	LowerLegL = "LowerLeg", LowerLegR = "LowerLeg",
	FootL = "Foot", FootR = "Foot",
}
Rig.SizeOf = SIZE_OF

local COLOR_SLOT = {
	Pelvis = "Singlet", Torso = "Singlet", Head = "Skin",
	UpperArmL = "Skin", UpperArmR = "Skin", LowerArmL = "Skin", LowerArmR = "Skin",
	HandL = "Skin", HandR = "Skin",
	UpperLegL = "Skin", UpperLegR = "Skin", LowerLegL = "Skin", LowerLegR = "Skin",
	FootL = "Shoe", FootR = "Shoe",
}

-- Создать видимую модель (только на клиенте). palette: {Skin, Singlet, Trim, Shoe, Headgear, Anklet, Eye, Hair}
function Rig.Build(name, palette)
	local model = Instance.new("Model")
	model.Name = name
	local parts = {}
	local list = {}
	local function mk(pname, size, slot)
		local p = Instance.new("Part")
		p.Name = pname
		p.Size = size
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Color = palette[slot] or Color3.new(1, 0, 1)
		p.Parent = model
		parts[pname] = p
		table.insert(list, p)
		return p
	end
	for _, n in ipairs(Rig.MainParts) do
		mk(n, Rig.Dims[SIZE_OF[n]], COLOR_SLOT[n])
	end
	for _, d in ipairs(Rig.Details) do
		local p = mk(d[1], d[3], d[5])
		if d[5] == "Eye" then
			p.Material = Enum.Material.SmoothPlastic
		end
	end
	model.PrimaryPart = parts.Pelvis
	return model, parts, list
end

local DEFAULT_KNEE_L = Vector3.new(-0.25, 0, 1)
local DEFAULT_KNEE_R = Vector3.new(0.25, 0, 1)
local DEFAULT_ELBOW_L = Vector3.new(-1, -0.7, -0.5)
local DEFAULT_ELBOW_R = Vector3.new(1, -0.7, -0.5)

-- Рассчитать CFrame всех частей.
-- pose: hip (x,y,f), hipRot, chest, head (градусы), look (0..1),
--       footL/footR/handL/handR — МИРОВЫЕ точки (лодыжка/запястье),
--       footLRot/footRRot (градусы, относительно корня), kneeL/kneeR/elbowL/elbowR — направления (x,y,f)
-- rootCF — точка на полу между ног, LookVector = куда смотрит борец.
-- out — таблица для результата (переиспользуется). lookAt — мировая точка для взгляда.
function Rig.Solve(rootCF, pose, out, lookAt)
	out = out or {}
	local rootRot = rootCF.Rotation
	local pelvis = rootCF * CFrame.new(L(pose.hip)) * rotYPR(pose.hipRot)
	out.Pelvis = pelvis
	local chest = pelvis * CFrame.new(0, Rig.Len.WaistUp, 0) * rotYPR(pose.chest)
	out.Torso = chest * CFrame.new(0, Rig.Dims.Torso.Y / 2, 0)

	-- голова (+ доворот взгляда к сопернику)
	local neck = chest * CFrame.new(0, Rig.Len.ChestToNeck, 0)
	local headRot = rotYPR(pose.head)
	local look = pose.look or 0
	if lookAt and look > 0 then
		local to = neck:PointToObjectSpace(lookAt)
		local flat = math.sqrt(to.X * to.X + to.Z * to.Z)
		if flat > 0.05 then
			local yaw = math.clamp(math.atan2(-to.X, -to.Z), -1.2, 1.2)
			local pitch = math.clamp(math.atan2(to.Y, flat), -0.8, 0.7)
			local lookRot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
			headRot = headRot:Lerp(lookRot * CFrame.Angles(-rad(pose.head.X) * 0.25, 0, 0), look)
		end
	end
	local head = neck * headRot
	out.Head = head * CFrame.new(0, Rig.Len.NeckToHead, 0)
	out.NeckPoint = neck.Position

	-- руки
	local fwd = rootCF.LookVector
	local function arm(side, sx, target, poleLocal)
		local sh = (chest * CFrame.new(sx * Rig.Len.ShoulderX, Rig.Len.ShoulderY, 0)).Position
		local pole = rootRot * L(poleLocal)
		local elbow, wrist = solve2(sh, target, Rig.Len.UpperArm, Rig.Len.LowerArm, pole)
		local front = -pole
		if front:Dot(fwd) < -0.2 then
			front = front + fwd
		end
		out["UpperArm" .. side] = frameUp((sh + elbow) / 2, sh - elbow, front)
		out["LowerArm" .. side] = frameUp((elbow + wrist) / 2, elbow - wrist, front)
		local dir = (wrist - elbow).Unit
		out["Hand" .. side] = frameUp(wrist + dir * 0.2, -dir, front)
		out["Shoulder" .. side] = sh
		out["Elbow" .. side] = elbow
	end
	arm("L", -1, pose.handL, pose.elbowL or DEFAULT_ELBOW_L)
	arm("R", 1, pose.handR, pose.elbowR or DEFAULT_ELBOW_R)

	-- ноги
	local function leg(side, sx, target, poleLocal, footRot)
		local hip = (pelvis * CFrame.new(sx * Rig.Len.HipX, Rig.Len.HipY, 0)).Position
		local pole = rootRot * L(poleLocal)
		local knee, ankle = solve2(hip, target, Rig.Len.UpperLeg, Rig.Len.LowerLeg, pole)
		out["UpperLeg" .. side] = frameUp((hip + knee) / 2, hip - knee, pole)
		out["LowerLeg" .. side] = frameUp((knee + ankle) / 2, knee - ankle, pole)
		local ankleCF = CFrame.new(ankle) * rootRot * rotYPR(footRot or Vector3.zero)
		out["Foot" .. side] = ankleCF * CFrame.new(0, -0.15, -0.24)
		out["Knee" .. side] = knee
		out["Ankle" .. side] = ankle
	end
	leg("L", -1, pose.footL, pose.kneeL or DEFAULT_KNEE_L, pose.footLRot)
	leg("R", 1, pose.footR, pose.kneeR or DEFAULT_KNEE_R, pose.footRRot)

	for _, d in ipairs(Rig.Details) do
		out[d[1]] = out[d[2]] * d[4]
	end
	return out
end

return Rig
