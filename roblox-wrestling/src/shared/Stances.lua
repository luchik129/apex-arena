--!nonstrict
-- Позы позиционной борьбы (клинч за ноги, захват головы, партер, на спине) и судьи.
-- Каждая позиция задаётся несколькими опорными позами, а итоговая поза — их смесь по
-- счётчику m (кто побеждает в позиции), качанию корпуса (sway) и удержаниям.
-- Поэтому видно, кто выигрывает: защитник всё дальше отбрасывает ноги, атакующий
-- поднимается с ногой, нижний всё сильнее заваливается на спину и т.д.
--
-- Координаты как в Anims.lua: V(x вправо, y вверх, f вперёд) от корня борца;
-- AT(часть, x, y, z, запасная) — точка на теле соперника.

local Pose = require(script.Parent.Pose)
local Anims = require(script.Parent.Anims)

local V = Vector3.new
local function AT(part, x, y, z, fb)
	return { part = part, o = V(x, y, z), fb = fb }
end
local function merge(...)
	local r = {}
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		if t then
			for k, v in pairs(t) do
				r[k] = v
			end
		end
	end
	return r
end

local P = Anims.Poses
local Stances = {}
local S = {}
Stances.P = S

------------------------------------------------------------------------------------------
-- Клинч за ноги (атакующий o у якоря, защитник d напротив)
------------------------------------------------------------------------------------------
S.LegO_lo = merge(P.StuckLow, {
	handL = AT("LowerLegR", 0.1, -0.2, 0.32, V(-0.6, 0.7, 1.7)),
	handR = AT("LowerLegL", -0.1, -0.2, 0.32, V(0.6, 0.7, 1.7)),
})
S.LegO = {
	SingleLeg = P.SingleContact,
	DoubleLeg = P.DoubleContact,
	HighCrotch = P.HighCrotchContact,
}
S.LegO_hi = {
	SingleLeg = {
		hip = V(-0.35, 2.1, 0.15), hipRot = V(26, 0, 0), chest = V(18, 0, 0), head = V(-25, -15, 0), look = 0,
		footR = V(0.25, 0.3, 0.35), kneeR = V(0.3, 0, 1), footRRot = V(0, 0, 0),
		footL = V(-0.75, 0.3, -0.5), kneeL = V(-0.4, 0, 1), footLRot = V(0, 15, 0),
		handL = AT("LowerLegR", 0.1, -0.3, 0.3, V(-0.5, 1.6, 1.2)),
		handR = AT("LowerLegR", -0.1, 0.1, 0.3, V(-0.1, 1.7, 1.2)),
		elbowL = V(-1, -0.4, -0.2), elbowR = V(0.7, -0.8, -0.2),
	},
	DoubleLeg = merge(P.DoubleContact, {
		hip = V(0.1, 1.5, 0.6), hipRot = V(46, 0, 0), chest = V(6, 0, 6), head = V(-35, -12, 8),
		footR = V(0.45, 0.3, 0.35), kneeR = V(0.2, 0, 1), footRRot = V(0, 0, 0),
		footL = V(-0.65, 0.3, -0.9), kneeL = V(-0.4, -0.2, 1), footLRot = V(0, 15, 0),
	}),
	HighCrotch = merge(P.HighCrotchContact, {
		hip = V(-0.45, 1.8, 0.3), hipRot = V(32, -10, 0),
		footR = V(0.3, 0.3, 0.35), kneeR = V(0.3, 0, 1), footRRot = V(0, 0, 0),
		footL = V(-0.95, 0.3, -0.6),
	}),
}
S.LegD_lo = Anims.Poses.SprawlOnTop
S.LegD = {
	SingleLeg = merge(P.DefCaught, { footR = V(0.5, 0.35, 0.75) }),
	DoubleLeg = P.DefCaught,
	HighCrotch = P.DefCaught,
}
S.LegD_hi = {
	SingleLeg = {
		hip = V(0.05, 2.5, -0.25), hipRot = V(-4, -10, 8), chest = V(14, 0, 0), head = V(-20, 0, 0), look = 0,
		footR = V(0.35, 1.4, 1.05), kneeR = V(0.3, 0.2, 1), footRRot = V(-20, 0, 0),
		footL = V(-0.35, 0.3, -0.3), kneeL = V(-0.3, 0, 1),
		handL = AT("Torso", -0.5, 0.6, -0.55, V(-0.4, 2.8, 1.3)),
		handR = AT("Head", 0.3, 0.1, 0.4, V(0.4, 2.9, 1.3)),
		elbowL = V(-1, 0.2, -0.2), elbowR = V(1, 0.2, -0.2),
	},
	DoubleLeg = merge(P.DefCaught, {
		hip = V(0, 2.4, -0.4), hipRot = V(-10, 0, 0), chest = V(10, 0, 0), head = V(-10, 0, 0),
		footL = V(-0.35, 0.3, 0.2), footR = V(0.35, 0.3, 0.3),
	}),
	HighCrotch = {
		hip = V(0.1, 2.45, -0.3), hipRot = V(-6, 0, -12), chest = V(15, 0, 0), head = V(-20, 0, 0), look = 0,
		footR = V(0.45, 1.15, 0.85), kneeR = V(0.4, 0.1, 1),
		footL = V(-0.35, 0.3, -0.35), kneeL = V(-0.3, 0, 1),
		handL = AT("Torso", -0.45, 0.4, 0.55, V(-0.5, 2.2, 1.2)),
		handR = AT("Torso", 0.45, 0.4, 0.55, V(0.5, 2.2, 1.2)),
		elbowL = V(-1, 0.2, -0.2), elbowR = V(1, 0.2, -0.2),
	},
}

------------------------------------------------------------------------------------------
-- Захват головы (d — внизу у якоря, на коленях; o — сверху в спроуле)
------------------------------------------------------------------------------------------
S.FrontD = {
	hip = V(0, 1.3, 0.05), hipRot = V(55, 0, 0), chest = V(20, 0, 0), head = V(-5, 0, 0), look = 0,
	footR = V(0.45, 0.33, -1.05), kneeR = V(0.1, -0.8, 0.8), footRRot = V(70, 0, 0),
	footL = V(-0.5, 0.33, -1.1), kneeL = V(-0.1, -0.8, 0.8), footLRot = V(70, 0, 0),
	handL = AT("LowerLegR", 0.1, 0.1, 0.32, V(-0.6, 0.8, 1.6)),
	handR = AT("LowerLegL", -0.1, 0.1, 0.32, V(0.6, 0.8, 1.6)),
	elbowL = V(-1, 0, 0), elbowR = V(1, 0, 0),
}
S.FrontD_hi = merge(S.FrontD, { -- распластан: голова вниз, руки на ковре
	hip = V(0, 1.0, -0.15), hipRot = V(74, 0, 0), chest = V(10, 0, 0), head = V(25, 0, 0),
	handL = V(-0.75, 0.27, 0.9), handR = V(0.75, 0.27, 0.9),
	elbowL = V(-1, 0.3, -0.3), elbowR = V(1, 0.3, -0.3),
})
S.FrontD_lo = merge(S.FrontD, { -- поднимает голову, руки на поясе соперника
	hip = V(0, 1.75, 0.1), hipRot = V(38, 0, 0), chest = V(10, 0, 0), head = V(-45, 0, 0),
	handL = AT("Pelvis", 0.5, 0.1, -0.3, V(-0.5, 2.0, 1.5)),
	handR = AT("Pelvis", -0.5, 0.1, -0.3, V(0.5, 2.0, 1.5)),
})
S.FrontO = merge(P.SprawlFull, { -- захват головы: рука вокруг головы, вторая на плече
	hip = V(0, 1.2, -1.45), hipRot = V(66, 0, 0), chest = V(10, 0, 0), head = V(-50, 0, 0),
	handL = AT("Head", 0.45, 0.0, 0.1, V(-0.5, 1.2, 1.0)),
	handR = AT("UpperArmL", 0, 0.3, 0.3, V(0.6, 1.2, 1.0)),
	elbowL = V(-1, 0.2, -0.3), elbowR = V(1, 0.3, -0.3),
})
S.FrontO_hi = merge(S.FrontO, { hip = V(0, 1.0, -1.65), hipRot = V(76, 0, 0), chest = V(4, 0, 0) })
S.FrontO_lo = merge(S.FrontO, {
	hip = V(0, 1.8, -0.9), hipRot = V(42, 0, 0), chest = V(18, 0, 0), head = V(-35, 0, 0),
	footL = V(-0.7, 0.3, -2.3), footR = V(0.7, 0.3, -2.0),
	footLRot = V(30, 0, 0), footRRot = V(30, 0, 0),
	kneeL = V(-0.3, -0.5, 1), kneeR = V(0.3, -0.5, 1),
})

------------------------------------------------------------------------------------------
-- Партер. d — нижний у якоря, o — верхний справа: корень o = корень d + (1.3, -0.25).
-- В координатах o нижний находится в точке (-1.3, 0, +0.25).
------------------------------------------------------------------------------------------
S.MatD = {
	Base = P.Bottom,
	Flat = {
		hip = V(0, 0.62, -0.75), hipRot = V(86, 0, 0), chest = V(0, 0, 0), head = V(-55, 0, 0), look = 0,
		footL = V(-0.5, 0.26, -2.95), footR = V(0.5, 0.26, -2.95),
		footLRot = V(90, 0, 0), footRRot = V(90, 0, 0),
		kneeL = V(-0.2, -1, 0), kneeR = V(0.2, -1, 0),
		handL = V(-0.9, 0.27, 1.0), handR = V(0.9, 0.27, 1.0),
		elbowL = V(-1, 0.4, -0.3), elbowR = V(1, 0.4, -0.3),
	},
	Up = {
		hip = V(0, 2.35, -0.15), hipRot = V(22, 0, 0), chest = V(12, 0, 0), head = V(-20, 0, 0), look = 0,
		footL = V(-0.6, 0.3, -0.1), footR = V(0.6, 0.3, 0.1),
		kneeL = V(-0.3, 0, 1), kneeR = V(0.3, 0, 1),
		handL = V(-0.3, 2.15, 0.55), handR = V(0.3, 2.15, 0.55),
		elbowL = V(-1, -0.3, 0), elbowR = V(1, -0.3, 0),
	},
	Sit = {
		hip = V(0, 0.62, -0.5), hipRot = V(-14, 0, 0), chest = V(18, 0, 0), head = V(-10, 0, 0), look = 0,
		footL = V(-0.55, 0.3, 1.55), footR = V(0.55, 0.3, 1.45),
		kneeL = V(-0.2, 1, 0.3), kneeR = V(0.2, 1, 0.3),
		handL = V(-1.05, 0.27, -0.6), handR = V(1.05, 0.27, -0.55),
		elbowL = V(-1, 0, 0.4), elbowR = V(1, 0, 0.4),
	},
}
S.MatO = {
	Base = P.Top,
	Flat = {
		hip = V(-0.35, 1.25, -0.1), hipRot = V(45, 40, -14), chest = V(30, 18, -16), head = V(-30, 25, 0), look = 0,
		footL = V(-0.6, 0.35, -1.25), footR = V(0.6, 0.35, -0.8),
		footLRot = V(70, 0, 0), footRRot = V(70, 0, 0),
		kneeL = V(-0.2, -0.85, 1), kneeR = V(0.2, -0.85, 1),
		handL = AT("Pelvis", -0.62, 0.0, 0.2, V(-1.9, 0.9, 0.1)),
		handR = AT("UpperArmR", 0, -0.2, 0.2, V(-1.0, 0.8, 1.2)),
		elbowL = V(-0.4, -0.6, -1), elbowR = V(0.8, -0.6, -0.4),
	},
	Up = {
		hip = V(-1.2, 2.15, -0.85), hipRot = V(28, 0, 0), chest = V(18, 0, 0), head = V(-20, 0, 0), look = 0,
		footL = V(-1.75, 0.3, -1.05), footR = V(-0.65, 0.3, -1.0),
		kneeL = V(-0.3, 0, 1), kneeR = V(0.3, 0, 1),
		handL = AT("Pelvis", -0.35, 0.1, -0.55, V(-1.6, 2.2, -0.2)),
		handR = AT("Pelvis", 0.35, 0.1, -0.55, V(-1.0, 2.2, -0.2)),
		elbowL = V(-1, -0.3, 0), elbowR = V(1, -0.3, 0),
	},
	Sit = {
		hip = V(-1.25, 1.6, -1.05), hipRot = V(20, 0, 0), chest = V(25, 0, 0), head = V(-25, 0, 0), look = 0,
		footL = V(-1.7, 0.35, -2.2), footR = V(-0.8, 0.35, -2.2),
		footLRot = V(70, 0, 0), footRRot = V(70, 0, 0),
		kneeL = V(-0.2, -0.85, 1), kneeR = V(0.2, -0.85, 1),
		handL = AT("Torso", -0.55, -0.2, -0.3, V(-1.7, 1.7, 0)),
		handR = AT("Torso", 0.55, -0.2, -0.3, V(-0.9, 1.7, 0)),
		elbowL = V(-1, -0.3, 0), elbowR = V(1, -0.3, 0),
	},
}

------------------------------------------------------------------------------------------
-- На спине. hipRot = (p, -90, -90): тело лежит на боку головой вперёд,
-- p = 90 — на животе, 0 — на боку (лицом к верхнему), -90 — на спине.
------------------------------------------------------------------------------------------
S.ExpD_side = {
	hip = V(0, 0.75, -0.4), hipRot = V(15, -90, -90), chest = V(0, 0, 0), head = V(-10, 0, 0), look = 0,
	footL = V(-0.35, 0.3, -2.4), footR = V(0.25, 0.6, -2.2),
	footLRot = V(0, 0, 0), footRRot = V(0, 0, 0),
	kneeL = V(1, 0.3, 0.3), kneeR = V(1, 0.4, 0.4),
	handL = V(-0.6, 0.3, 1.5), handR = AT("Torso", 0.0, 0.2, -0.55, V(0.7, 1.0, 1.2)),
	elbowL = V(-1, 0, 0), elbowR = V(1, 0, -0.5),
}
S.ExpD_back = {
	hip = V(0, 0.62, -0.4), hipRot = V(-84, -90, -90), chest = V(0, 0, 0), head = V(-5, 0, 0), look = 0,
	footL = V(-0.55, 0.3, -1.75), footR = V(0.55, 0.3, -1.75),
	footLRot = V(0, 0, 0), footRRot = V(0, 0, 0),
	kneeL = V(-0.2, 1, 0), kneeR = V(0.2, 1, 0),
	handL = V(-1.25, 0.3, 1.2), handR = AT("Torso", 0.0, 0.0, -0.55, V(0.9, 1.0, 1.0)),
	elbowL = V(-1, 0.3, 0), elbowR = V(1, 0.3, 0),
}
S.ExpD_cradle = merge(S.ExpD_back, { -- скручен колыбелью: колени к голове
	hip = V(0, 0.7, -0.2), hipRot = V(-60, -90, -90),
	footL = V(-0.4, 0.9, 0.2), footR = V(0.3, 1.0, 0.3),
	kneeL = V(0, 1, 1), kneeR = V(0, 1, 1),
	handL = V(-0.9, 0.3, 0.9), handR = V(0.4, 0.9, 0.7),
})
S.ExpO_half = {
	hip = V(-0.2, 1.3, 0.25), hipRot = V(55, 80, 0), chest = V(20, 0, 0), head = V(-35, 0, 0), look = 0,
	footL = V(0.6, 0.35, 1.0), footR = V(0.75, 0.35, -0.5),
	footLRot = V(70, 80, 0), footRRot = V(70, 80, 0),
	kneeL = V(-0.3, -0.8, 1), kneeR = V(0.3, -0.8, 1),
	handL = AT("Head", 0.4, -0.2, 0.3, V(-1.3, 0.7, 2.1)),
	handR = AT("UpperLegR", 0, 0.2, 0, V(-1.3, 0.8, 0.0)),
	elbowL = V(-0.5, 0.2, -1), elbowR = V(0.6, -0.2, -1),
}
S.ExpO_cradle = merge(S.ExpO_half, {
	hip = V(-0.1, 1.35, 0.35), hipRot = V(45, 80, 0),
	handL = AT("Head", 0.35, 0.0, 0.4, V(-1.3, 0.8, 1.6)),
	handR = AT("LowerLegR", 0, 0.5, 0, V(-1.3, 1.0, 0.6)),
})

------------------------------------------------------------------------------------------
-- Судья
------------------------------------------------------------------------------------------
S.RefStand = {
	hip = V(0, 2.55, -0.05), hipRot = V(6, 0, 0), chest = V(6, 0, 0), head = V(-8, 0, 0), look = 0.9,
	footL = V(-0.55, 0.3, 0), footR = V(0.55, 0.3, 0.05),
	kneeL = V(-0.2, 0, 1), kneeR = V(0.2, 0, 1),
	handL = V(-1.05, 1.55, 0.25), handR = V(1.05, 1.55, 0.25),
	elbowL = V(-1, -0.3, -1), elbowR = V(1, -0.3, -1),
}
S.RefCrouch = merge(S.RefStand, {
	hip = V(0, 1.95, -0.35), hipRot = V(28, 0, 0), chest = V(18, 0, 0), head = V(-40, 0, 0),
	footL = V(-0.75, 0.3, 0.05), footR = V(0.75, 0.3, 0.1),
	kneeL = V(-0.5, 0, 1), kneeR = V(0.5, 0, 1),
	handL = V(-0.6, 1.45, 0.55), handR = V(0.6, 1.45, 0.55),
	elbowL = V(-1, 0.2, -0.3), elbowR = V(1, 0.2, -0.3),
})
S.RefKneel = merge(S.RefStand, {
	hip = V(0, 1.6, -0.3), hipRot = V(12, 0, 0), chest = V(25, 0, 0), head = V(-45, 0, 0),
	footL = V(-0.55, 0.3, 0.65), kneeL = V(-0.2, 0, 1),
	footR = V(0.5, 0.35, -1.15), kneeR = V(0.1, -0.9, 0.6), footRRot = V(70, 0, 0),
	handL = V(-0.5, 1.45, 0.75), handR = V(0.85, 1.25, 0.6),
})
S.RefProne = {
	hip = V(0, 0.62, -1.2), hipRot = V(84, 0, 0), chest = V(-30, 0, 0), head = V(-40, 0, 0), look = 0.8,
	footL = V(-0.5, 0.26, -3.4), footR = V(0.5, 0.26, -3.4),
	footLRot = V(90, 0, 0), footRRot = V(90, 0, 0),
	kneeL = V(-0.2, -1, 0), kneeR = V(0.2, -1, 0),
	handL = V(-0.55, 0.3, 0.8), handR = V(0.55, 0.3, 0.8),
	elbowL = V(-0.6, -1, 0), elbowR = V(0.6, -1, 0),
}
-- победитель с поднятой рукой (руку поднимает судья)
S.Raised = merge(P.Stance, {
	hip = V(0, 2.6, 0), hipRot = V(4, 0, 0), chest = V(4, 0, 0), head = V(-5, 0, 0), look = 0,
	footL = V(-0.5, 0.3, 0), footR = V(0.5, 0.3, 0),
	kneeL = V(-0.2, 0, 1), kneeR = V(0.2, 0, 1),
	handL = V(-1.05, 1.55, 0.2), handR = V(1.05, 1.55, 0.2),
	elbowL = V(-1, -0.3, -1), elbowR = V(1, -0.3, -1),
})

------------------------------------------------------------------------------------------
-- Смешивание поз (с точками на сопернике — поэтому смешиваем уже мировые точки)
------------------------------------------------------------------------------------------
local function toWorld(pose, rootCF, opp)
	return Pose.Worldify(Pose.Copy(pose), rootCF, opp)
end

local function mix(a, b, w)
	if w <= 0 then
		return a
	elseif w >= 1 then
		return b
	end
	local r = {}
	for k, v in pairs(a) do
		local u = b[k]
		if u ~= nil and type(v) == type(u) and k ~= "__world" then
			r[k] = Pose.Lerp(v, u, w)
		else
			r[k] = v
		end
	end
	for k, u in pairs(b) do
		if r[k] == nil then
			r[k] = u
		end
	end
	return r
end
Stances.Mix = mix

local function tri(lo, mid, hi, m, rootCF, opp)
	local wl = toWorld(lo, rootCF, opp)
	local wm = toWorld(mid, rootCF, opp)
	local wh = toWorld(hi, rootCF, opp)
	if m < 0.5 then
		return mix(wl, wm, m * 2)
	end
	return mix(wm, wh, (m - 0.5) * 2)
end

local function shift(pose, key, dv)
	if pose[key] then
		pose[key] = pose[key] + dv
	end
end

-- Итоговая (мировая) поза борца в позиции.
-- info: { state, role ("o"/"d"), sub, kind, m, sway, hold (своё удержание), now }
function Stances.Get(info, rootCF, opp)
	local st, role, m = info.state, info.role, info.m or 0.5
	local sway = info.sway or 0
	local pose
	if st == "Leg" then
		local kind = info.kind or "DoubleLeg"
		if role == "o" then
			pose = tri(S.LegO_lo, S.LegO[kind], S.LegO_hi[kind], m, rootCF, opp)
		else
			pose = tri(S.LegD_lo, S.LegD[kind], S.LegD_hi[kind], m, rootCF, opp)
			-- качание: вес на ногах (вперёд) — момент атакующего, назад — момент защитника
			shift(pose, "hipRot", V(-sway * 6, 0, 0))
			shift(pose, "hip", V(0, 0, sway * 0.16))
		end
	elseif st == "Front" then
		if role == "o" then
			pose = tri(S.FrontO_lo, S.FrontO, S.FrontO_hi, m, rootCF, opp)
			shift(pose, "hip", V(sway * 0.25, 0, 0))
		else
			pose = tri(S.FrontD_lo, S.FrontD, S.FrontD_hi, m, rootCF, opp)
			shift(pose, "head", V(0, sway * 25, 0))
		end
	elseif st == "Mat" or (st == "Stopped" and info.sub) then
		local sub = info.sub or "Base"
		if role == "o" then
			pose = toWorld(S.MatO[sub] or S.MatO.Base, rootCF, opp)
			-- контроль: чем больше m, тем плотнее навалился
			shift(pose, "hipRot", V(m * 10 - 5, 0, 0))
			if info.hold == "Ride" or info.hold == "Lock" then
				shift(pose, "chest", V(8, 0, 0))
			end
		else
			pose = toWorld(S.MatD[sub] or S.MatD.Base, rootCF, opp)
			shift(pose, "hipRot", V(sway * 4, 0, 0))
			if info.hold == "Base" then
				shift(pose, "chest", V(-8, 0, 0))
			end
		end
	elseif st == "Exposure" then
		local kind = info.kind or "Half"
		if role == "d" then
			local back = (kind == "Cradle") and S.ExpD_cradle or S.ExpD_back
			pose = mix(toWorld(S.ExpD_side, rootCF, opp), toWorld(back, rootCF, opp), math.clamp(m, 0, 1))
			if info.hold == "Bridge" then
				shift(pose, "hip", V(0, 0.35, 0))
			end
		else
			pose = toWorld((kind == "Cradle") and S.ExpO_cradle or S.ExpO_half, rootCF, opp)
			if info.hold == "Sink" then
				shift(pose, "chest", V(10, 0, 0))
			end
		end
	elseif st == "Over" then
		pose = toWorld(S.Raised, rootCF, opp)
		if role == "o" then
			-- рука победителя вверх (правая)
			pose.handR = rootCF * V(0.9, 4.6, -0.3)
			pose.elbowR = V(1, 0, 0)
		end
	end
	if pose then
		pose.__world = true
	end
	return pose
end

return Stances
