--!nonstrict
-- Решатель поз борца (пропорции скелета + IK).
-- Каждый кадр считаем, где должна быть каждая часть скелета: таз и корпус — прямой кинематикой,
-- руки и ноги — двухзвенной IK (обратной кинематикой) к целевым точкам. Поэтому ступни стоят
-- на ковре, а руки хватают ровно то место соперника, куда указывает анимация (под колено, за шею).
-- Результат переводит в Motor6D.Transform R15-рига модуль Body.
--
-- Координаты поз: (x, y, f) — x вправо, y вверх, f ВПЕРЁД (в Roblox «вперёд» = -Z,
-- поэтому при расчёте f переворачиваем).
--
-- Свою модель можно поставить вместо рига, сохранив имена частей и суставов R15
-- (см. DESIGN.md → «Персонажи») — расчёт поз от внешнего вида не зависит.

local Rig = {}

local rad = math.rad

Rig.Dims = {
	Pelvis = Vector3.new(1.5, 0.75, 0.9),
	Torso = Vector3.new(1.75, 1.6, 1.0),
	Head = Vector3.new(1.12, 1.12, 1.12), -- шар
	UpperArm = Vector3.new(0.52, 1.1, 0.52),
	LowerArm = Vector3.new(0.46, 1.0, 0.46),
	Hand = Vector3.new(0.46, 0.46, 0.46), -- шар (кулак)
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

-- Список основных частей скелета
Rig.MainParts = {
	"Pelvis", "Torso", "Head",
	"UpperArmL", "LowerArmL", "HandL",
	"UpperArmR", "LowerArmR", "HandR",
	"UpperLegL", "LowerLegL", "FootL",
	"UpperLegR", "LowerLegR", "FootR",
}

-- Внешний вид поверх скелета (запекается в риг tools/bake/riggen.lua, приварен Weld к своей части).
-- Руки и ноги рига (UpperArm, LowerLeg ...) невидимы — видны скруглённые «мышцы» из цилиндров
-- и шары в суставах, поэтому на сгибах нет щелей и углов. Голова — шар с челюстью, кисти — шары.
-- { имя, родитель, размер, смещение от родителя, цветовой слот, форма ("Ball" | "Cyl" | "CylY" | nil = блок), тень }
-- CylY — цилиндр вдоль оси кости (Y): размер задаётся как (длина, диаметр, диаметр).
-- Слоты Sleeve/Pant/Collar: на ковре — кожа, вне ковра — разминочный костюм.
local CF, Vn = CFrame.new, Vector3.new
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- ось цилиндра X -> Y
Rig.Details = {
	-- голова и шлем-наушники
	{ "Jaw", "Head", Vn(0.62, 0.86, 0.86), CF(0, -0.22, -0.06) * UPRIGHT, "Skin", "CylY", true },
	{ "Nose", "Head", Vn(0.14, 0.24, 0.14), CF(0, -0.06, -0.55), "Skin", nil, false },
	{ "EyeL", "Head", Vn(0.13, 0.13, 0.13), CF(-0.19, 0.06, -0.5), "Eye", "Ball", false },
	{ "EyeR", "Head", Vn(0.13, 0.13, 0.13), CF(0.19, 0.06, -0.5), "Eye", "Ball", false },
	{ "EarL", "Head", Vn(0.2, 0.64, 0.64), CF(-0.56, -0.04, 0.02), "Headgear", "Cyl", true },
	{ "EarR", "Head", Vn(0.2, 0.64, 0.64), CF(0.56, -0.04, 0.02), "Headgear", "Cyl", true },
	-- ремень шлема: диск поперёк головы, снаружи виден только обод (через макушку к ушам)
	{ "Strap", "Head", Vn(0.2, 1.18, 1.18), CF(0, 0, 0.04) * CFrame.Angles(0, math.rad(90), 0), "Headgear", "Cyl", false },
	{ "ChinStrap", "Head", Vn(0.5, 0.16, 0.2), CF(0, -0.55, -0.38), "Headgear", nil, false },
	-- шея и корпус
	{ "Neck", "Torso", Vn(0.5, 0.6, 0.6), CF(0, 0.95, 0.02) * UPRIGHT, "Skin", "CylY", true },
	{ "Chest", "Torso", Vn(1.79, 0.55, 1.04), CF(0, 0.55, 0), "Collar", nil, true },
	{ "StrapL", "Torso", Vn(0.32, 0.6, 1.06), CF(-0.52, 0.52, 0), "Singlet", nil, false },
	{ "StrapR", "Torso", Vn(0.32, 0.6, 1.06), CF(0.52, 0.52, 0), "Singlet", nil, false },
	{ "Stripe", "Torso", Vn(1.8, 0.14, 1.05), CF(0, -0.1, 0), "Trim", nil, false },
	-- руки
	{ "DeltL", "UpperArmL", Vn(0.7, 0.7, 0.7), CF(0, 0.5, 0), "Sleeve", "Ball", true },
	{ "DeltR", "UpperArmR", Vn(0.7, 0.7, 0.7), CF(0, 0.5, 0), "Sleeve", "Ball", true },
	{ "BicepL", "UpperArmL", Vn(1.1, 0.54, 0.54), UPRIGHT, "Sleeve", "CylY", true },
	{ "BicepR", "UpperArmR", Vn(1.1, 0.54, 0.54), UPRIGHT, "Sleeve", "CylY", true },
	{ "ElbowL", "LowerArmL", Vn(0.46, 0.46, 0.46), CF(0, 0.5, 0), "Sleeve", "Ball", false },
	{ "ElbowR", "LowerArmR", Vn(0.46, 0.46, 0.46), CF(0, 0.5, 0), "Sleeve", "Ball", false },
	{ "ForearmL", "LowerArmL", Vn(1.0, 0.44, 0.44), UPRIGHT, "Sleeve", "CylY", true },
	{ "ForearmR", "LowerArmR", Vn(1.0, 0.44, 0.44), UPRIGHT, "Sleeve", "CylY", true },
	-- ноги: шорты синглета, бедро, колено, голень, борцовка выше щиколотки
	{ "ShortL", "UpperLegL", Vn(0.6, 0.76, 0.76), CF(0, 0.4, 0) * UPRIGHT, "Singlet", "CylY", true },
	{ "ShortR", "UpperLegR", Vn(0.6, 0.76, 0.76), CF(0, 0.4, 0) * UPRIGHT, "Singlet", "CylY", true },
	{ "ThighL", "UpperLegL", Vn(1.35, 0.7, 0.7), UPRIGHT, "Pant", "CylY", true },
	{ "ThighR", "UpperLegR", Vn(1.35, 0.7, 0.7), UPRIGHT, "Pant", "CylY", true },
	{ "KneeL", "LowerLegL", Vn(0.58, 0.58, 0.58), CF(0, 0.65, 0), "Pant", "Ball", true },
	{ "KneeR", "LowerLegR", Vn(0.58, 0.58, 0.58), CF(0, 0.65, 0), "Pant", "Ball", true },
	{ "ShinL", "LowerLegL", Vn(1.3, 0.54, 0.54), UPRIGHT, "Pant", "CylY", true },
	{ "ShinR", "LowerLegR", Vn(1.3, 0.54, 0.54), UPRIGHT, "Pant", "CylY", true },
	{ "ShoeTopL", "LowerLegL", Vn(0.5, 0.6, 0.6), CF(0, -0.42, 0) * UPRIGHT, "Shoe", "CylY", true },
	{ "ShoeTopR", "LowerLegR", Vn(0.5, 0.6, 0.6), CF(0, -0.42, 0) * UPRIGHT, "Shoe", "CylY", true },
	{ "Anklet", "LowerLegR", Vn(0.16, 0.64, 0.64), CF(0, -0.12, 0) * UPRIGHT, "Anklet", "CylY", false },
}

-- Части скелета, которые не рисуются (их заменяют детали выше)
Rig.Hidden = {
	UpperArmL = true, UpperArmR = true, LowerArmL = true, LowerArmR = true,
	UpperLegL = true, UpperLegR = true, LowerLegL = true, LowerLegR = true,
}
-- Скруглённые части скелета
Rig.Shape = { Head = "Ball", HandL = "Ball", HandR = "Ball" }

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

	return out
end

return Rig
