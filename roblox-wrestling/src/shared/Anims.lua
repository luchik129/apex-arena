--!nonstrict
-- Библиотека анимаций (ключевые кадры для процедурного рига).
-- V(x, y, f): x вправо, y вверх, f вперёд — относительно корня борца (точка на полу между ног).
-- AT(part, x, y, z, fb): точка на части тела СОПЕРНИКА в её локальных осях Roblox
--   (Y — вдоль кости вверх, -Z — «лицо» части, +Z — спина/задняя сторона). fb — запасная точка.
-- В парных связках root/yaw — положение корня относительно «якоря» (корня атакующего в начале).

local Pose = require(script.Parent.Pose)
local Moves = require(script.Parent.Moves)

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

local Anims = {}
Anims.Free = {}
Anims.Seq = {}

------------------------------------------------------------------------------------------
-- Опорные позы
------------------------------------------------------------------------------------------
local P = {}
Anims.Poses = P

P.Stance = Pose.Stance()

-- Партер, нижний (на коленях и руках)
P.Bottom = {
	hip = V(0, 1.72, -0.7), hipRot = V(80, 0, 0), chest = V(-2, 0, 0), head = V(-55, 0, 0), look = 0,
	footL = V(-0.45, 0.42, -2.0), footR = V(0.45, 0.42, -2.0),
	footLRot = V(75, 0, 0), footRRot = V(75, 0, 0),
	kneeL = V(-0.1, -1, 0.3), kneeR = V(0.1, -1, 0.3),
	handL = V(-0.7, 0.27, 1.05), handR = V(0.7, 0.27, 1.05),
	elbowL = V(-0.6, 0, -1), elbowR = V(0.6, 0, -1),
}

-- Партер, верхний — сбоку справа от нижнего (нижний у него слева), рука вокруг пояса
P.Top = {
	hip = V(-0.05, 1.62, -0.15), hipRot = V(22, 30, -16), chest = V(30, 12, -18), head = V(-35, 20, 0), look = 0,
	footL = V(-0.7, 0.35, -1.3), footR = V(0.55, 0.3, -0.1),
	footLRot = V(70, 0, 0), footRRot = V(0, 10, 0),
	kneeL = V(-0.2, -0.85, 1), kneeR = V(0.45, 0, 1),
	handL = AT("Pelvis", -0.62, 0.15, -0.5, V(-1.7, 1.4, 0)),
	handR = AT("LowerArmR", 0, 0.3, 0.1, V(-1.0, 0.9, 1.3)),
	elbowL = V(-0.4, -0.6, -1), elbowR = V(0.8, -0.6, -0.4),
}

-- Контактные позы проходов (атакующий)
P.SingleContact = {
	hip = V(-0.3, 1.38, 0.35), hipRot = V(38, 0, 0), chest = V(8, -5, 0), head = V(-42, 8, 0), look = 0.15,
	footR = V(0.35, 0.33, -0.3), kneeR = V(0.1, -0.7, 1), footRRot = V(70, 0, 0),
	footL = V(-0.8, 0.3, -1.2), kneeL = V(-0.4, -0.2, 1), footLRot = V(0, 20, 0),
	handL = AT("UpperLegR", 0.15, -0.55, 0.42, V(-0.6, 1.3, 1.5)),
	handR = AT("UpperLegR", -0.2, -0.2, 0.42, V(-0.1, 1.5, 1.6)),
	elbowL = V(-1, -0.4, -0.2), elbowR = V(0.7, -0.8, -0.2),
}

P.DoubleContact = {
	hip = V(0.15, 1.32, 0.4), hipRot = V(40, 0, 0), chest = V(10, 0, 8), head = V(-45, -10, 10), look = 0.1,
	footR = V(0.4, 0.33, -0.3), kneeR = V(0.1, -0.7, 1), footRRot = V(70, 0, 0),
	footL = V(-0.7, 0.3, -1.3), kneeL = V(-0.4, -0.2, 1), footLRot = V(0, 20, 0),
	handL = AT("UpperLegR", 0.1, -0.5, 0.42, V(-0.7, 1.2, 1.6)),
	handR = AT("UpperLegL", -0.1, -0.5, 0.42, V(0.7, 1.2, 1.6)),
	elbowL = V(-1, -0.2, 0), elbowR = V(1, -0.2, 0),
}

P.HighCrotchContact = {
	hip = V(-0.55, 1.42, 0.3), hipRot = V(36, -10, 0), chest = V(10, -8, -10), head = V(-40, 15, -8), look = 0.1,
	footR = V(0.2, 0.33, -0.25), kneeR = V(0, -0.7, 1), footRRot = V(70, 0, 0),
	footL = V(-0.95, 0.3, -1.2), kneeL = V(-0.4, -0.2, 1), footLRot = V(0, 20, 0),
	handR = AT("UpperLegR", -0.38, 0.25, 0.1, V(-0.3, 2.0, 1.7)),
	handL = AT("UpperLegR", 0.2, -0.55, 0.42, V(-1.0, 1.3, 1.5)),
	elbowL = V(-1, -0.3, -0.2), elbowR = V(0.8, -0.6, -0.4),
}

-- Защитник в контакте (ноги стоят, руки на спине атакующего)
P.DefCaught = {
	hip = V(0, 2.3, -0.15), hipRot = V(12, 0, 0), chest = V(22, 0, 0), head = V(-25, 0, 0), look = 0,
	footL = V(-0.6, 0.3, -0.25), footR = V(0.55, 0.3, 0.35),
	handL = AT("Torso", -0.45, 0.3, 0.55, V(-0.5, 2.0, 1.4)),
	handR = AT("Torso", 0.45, 0.3, 0.55, V(0.5, 2.0, 1.4)),
	elbowL = V(-1, 0.2, -0.2), elbowR = V(1, 0.2, -0.2),
}

P.SprawlFull = {
	hip = V(0, 1.05, -1.5), hipRot = V(72, 0, 0), chest = V(8, 0, 0), head = V(-60, 0, 0), look = 0.3,
	footL = V(-0.65, 0.24, -3.45), footR = V(0.65, 0.24, -3.35),
	footLRot = V(70, 0, 0), footRRot = V(70, 0, 0),
	kneeL = V(-0.2, -1, 0), kneeR = V(0.2, -1, 0),
	handL = V(-0.75, 0.9, 0.9), handR = V(0.75, 0.9, 0.9),
	elbowL = V(-1, 0, -0.5), elbowR = V(1, 0, -0.5),
}

P.DownblockFull = {
	hip = V(0, 1.85, -0.55), hipRot = V(35, 0, 0), chest = V(25, 0, 0), head = V(-35, 0, 0), look = 0.4,
	footL = V(-0.8, 0.3, -0.95), footR = V(0.6, 0.3, 0.05),
	handL = V(-0.45, 1.55, 1.45), handR = V(0.45, 1.55, 1.45),
	elbowL = V(-1, 0.3, -0.3), elbowR = V(1, 0.3, -0.3),
}

------------------------------------------------------------------------------------------
-- Одиночные действия (корень двигает контроллер)
------------------------------------------------------------------------------------------
local function shot(name, windupPose, contactPose)
	local m = Moves.Shots[name]
	local w, c = m.windup, m.windup + m.shoot
	Anims.Free[name] = Pose.Compile({
		frames = {
			{ t = 0 },
			merge(windupPose, { t = w, e = "out" }),
			merge(contactPose, { t = c, e = "snap" }),
			merge(contactPose, { t = c + 0.8, e = "lin" }),
		},
		hold = true,
	})
end

shot("SingleLeg", {
	hip = V(-0.1, 1.72, 0.05), hipRot = V(32, 8, 0), chest = V(10, -6, 0), head = V(-40, 0, 0),
	handL = V(-0.55, 2.25, 1.35), handR = V(0.35, 2.15, 1.45),
	footL = V(-0.75, 0.3, -0.6), footR = V(0.5, 0.3, 0.65), kneeL = V(-0.5, 0, 1), kneeR = V(0.4, 0, 1),
}, P.SingleContact)

shot("DoubleLeg", {
	hip = V(0, 1.62, 0.05), hipRot = V(35, 6, 0), chest = V(8, -4, 0), head = V(-45, 0, 0),
	handL = V(-0.6, 2.1, 1.3), handR = V(0.6, 2.1, 1.3),
	footL = V(-0.8, 0.3, -0.55), footR = V(0.6, 0.3, 0.6), kneeL = V(-0.5, 0, 1), kneeR = V(0.4, 0, 1),
}, P.DoubleContact)

shot("HighCrotch", {
	hip = V(-0.15, 1.72, 0.05), hipRot = V(30, 10, 0), chest = V(10, -6, -6), head = V(-40, 8, 0),
	handL = V(-0.6, 2.3, 1.3), handR = V(0.2, 2.4, 1.6),
	footL = V(-0.8, 0.3, -0.6), footR = V(0.45, 0.3, 0.65), kneeL = V(-0.5, 0, 1), kneeR = V(0.4, 0, 1),
}, P.HighCrotchContact)

Anims.Free.Sprawl = Pose.Compile({
	frames = {
		{ t = 0 },
		merge(P.SprawlFull, { t = 0.12, e = "snap" }),
		merge(P.SprawlFull, { t = 0.46, e = "lin" }),
		{ t = 0.72, e = "inout",
			hip = Pose.BASE, hipRot = Pose.BASE, chest = Pose.BASE, head = Pose.BASE, look = Pose.BASE,
			footL = Pose.BASE, footR = Pose.BASE, footLRot = Pose.BASE, footRRot = Pose.BASE,
			kneeL = Pose.BASE, kneeR = Pose.BASE, handL = Pose.BASE, handR = Pose.BASE,
			elbowL = Pose.BASE, elbowR = Pose.BASE },
	},
})

local function backToBase(t, keys)
	local f = { t = t, e = "inout" }
	for _, k in ipairs(keys) do
		f[k] = Pose.BASE
	end
	return f
end
local ALL = { "hip", "hipRot", "chest", "head", "look", "footL", "footR", "footLRot", "footRRot",
	"kneeL", "kneeR", "handL", "handR", "elbowL", "elbowR" }
Anims.ALL_KEYS = ALL

Anims.Free.Downblock = Pose.Compile({
	frames = {
		{ t = 0 },
		merge(P.DownblockFull, { t = 0.08, e = "snap" }),
		merge(P.DownblockFull, { t = 0.3, e = "lin" }),
		backToBase(0.48, ALL),
	},
})

-- Хендфайт
Anims.Free.Reach = Pose.Compile({
	frames = {
		{ t = 0 },
		{ t = 0.1, e = "out", chest = V(16, -14, 0), hip = V(0, 2.3, 0.05),
			handR = V(0.4, 3.3, 2.1), elbowR = V(1, -0.4, -0.4) },
		{ t = 0.24, e = "snap", chest = V(18, -18, 0), hip = V(0, 2.3, 0.18),
			handR = AT("Head", 0.05, -0.45, 0.45, V(0.3, 3.4, 2.7)), elbowR = V(1, -0.2, -0.4) },
		{ t = 0.34, e = "lin" },
	},
})

Anims.Free.Parry = Pose.Compile({
	frames = {
		{ t = 0 },
		{ t = 0.07, e = "out", handL = V(-0.15, 3.05, 2.15), chest = V(14, -2, 0) },
		{ t = 0.17, e = "snap", handL = V(-1.1, 2.5, 1.5), chest = V(14, -16, 0) },
		backToBase(0.26, { "handL", "chest" }),
	},
})

Anims.Free.Snap = Pose.Compile({
	frames = {
		{ t = 0 },
		{ t = 0.12, e = "out", hip = V(0, 2.25, -0.1), chest = V(20, -16, 0),
			handR = AT("Head", 0.05, -0.45, 0.45, V(0.3, 3.3, 2.5)), handL = V(-0.4, 2.7, 1.7) },
		{ t = 0.26, e = "snap", hip = V(0, 1.95, -0.5), chest = V(32, -8, 0),
			handR = V(0.25, 1.75, 1.25), handL = V(-0.35, 1.95, 1.35) },
		backToBase(0.42, { "hip", "chest", "handR", "handL" }),
	},
})

Anims.Free.Snapped = Pose.Compile({
	frames = {
		{ t = 0 },
		{ t = 0.12, e = "snap", hip = V(0, 1.95, 0.3), hipRot = V(32, 0, 0), chest = V(45, 0, 0),
			head = V(10, 0, 0), look = 0,
			handL = V(-0.7, 0.4, 1.7), handR = V(0.7, 0.4, 1.7), footR = V(0.55, 0.3, 0.95) },
		{ t = 0.5, e = "lin" },
		backToBase(0.75, { "hip", "hipRot", "chest", "head", "look", "handL", "handR", "footR" }),
	},
})

Anims.Free.Clear = Pose.Compile({
	frames = {
		{ t = 0 },
		{ t = 0.12, e = "out", chest = V(14, -20, 0),
			handL = AT("LowerArmR", 0, 0, 0, V(-0.1, 3.2, 2.1)) },
		{ t = 0.22, e = "snap", chest = V(12, 6, 0), handL = V(-1.05, 3.1, 1.55) },
		backToBase(0.3, { "chest", "handL" }),
	},
})

Anims.Free.Stunned = Pose.Compile({
	frames = {
		{ t = 0 },
		{ t = 0.1, e = "snap", handL = V(-1.15, 2.6, 0.9), handR = V(1.15, 2.6, 0.9),
			chest = V(2, -9, 0), hip = V(0, 2.38, -0.35) },
		backToBase(0.4, { "handL", "handR", "chest", "hip" }),
	},
})

Anims.Free.Whiff = Pose.Compile({
	frames = {
		{ t = 0 },
		{ t = 0.16, e = "out", hip = V(0, 1.0, 0.45), hipRot = V(62, 0, 0), chest = V(14, 0, 0),
			head = V(-50, 0, 0), look = 0,
			handL = V(-0.65, 0.28, 1.65), handR = V(0.65, 0.28, 1.65),
			footL = V(-0.6, 0.35, -1.5), footR = V(0.45, 0.35, -1.3),
			kneeL = V(-0.1, -1, 0.4), kneeR = V(0.1, -1, 0.4),
			footLRot = V(70, 0, 0), footRRot = V(70, 0, 0) },
		{ t = 0.42, e = "lin" },
		backToBase(0.8, ALL),
	},
})

------------------------------------------------------------------------------------------
-- Парные связки
------------------------------------------------------------------------------------------
local function R(x, f, yaw)
	return { root = V(x, 0, f), yaw = yaw }
end
local function finalOf(seqName, role)
	local fo = Moves.Sequences[seqName].final[role]
	return R(fo[1], fo[2], fo[3])
end
local function seq(name, A, D)
	Anims.Seq[name] = {
		A = Pose.Compile({ frames = A, hold = true }),
		D = Pose.Compile({ frames = D, hold = true }),
	}
end
local function F(t, e, ...)
	local f = merge(...)
	f.t = t
	f.e = e
	return f
end

local dD = Moves.Sequences.TD_Double.dDist
seq("TD_Double", {
	F(0, nil, R(0, 0, 0), P.DoubleContact),
	F(0.35, "inout", R(0, 0.55, 0), P.DoubleContact, {
		hip = V(0.1, 1.6, 0.35), hipRot = V(35, 0, 0),
		footR = V(0.45, 0.3, 0.45), kneeR = V(0.2, 0, 1), footRRot = V(0, 0, 0),
		footL = V(-0.65, 0.3, -0.8) }),
	F(0.75, "in", R(0, 1.0, 0), P.DoubleContact, {
		hip = V(0.1, 1.22, 0.55), hipRot = V(58, 0, 0), chest = V(8, 0, 0), head = V(-45, 0, 0),
		footR = V(0.45, 0.33, -0.65), kneeR = V(0.1, -0.7, 1), footRRot = V(70, 0, 0),
		footL = V(-0.6, 0.33, -1.05), kneeL = V(-0.2, -0.7, 1), footLRot = V(70, 0, 0) }),
	F(1.1, "inout", R(-0.15, 1.45, 300), P.Top, {
		hip = V(-0.1, 1.4, 0.0), handL = V(-1.4, 1.2, 0.4), handR = V(-0.8, 1.0, 1.2) }),
	F(1.5, "inout", finalOf("TD_Double", "A"), P.Top),
}, {
	F(0, nil, R(0, dD, 180), P.DefCaught),
	F(0.35, "inout", R(0, dD + 0.4, 180), P.DefCaught, {
		hip = V(0, 2.45, -0.45), hipRot = V(-12, 0, 0), chest = V(12, 0, 0), head = V(-10, 0, 0),
		footL = V(-0.3, 0.6, 0.25), footR = V(0.3, 0.6, 0.3) }),
	F(0.75, "in", R(0, dD + 1.05, 180), {
		hip = V(0, 0.62, -0.55), hipRot = V(-78, 0, 0), chest = V(-6, 0, 0), head = V(25, 0, 0), look = 0,
		footL = V(-0.35, 1.45, 0.75), footR = V(0.35, 1.5, 0.8),
		footLRot = V(0, 0, 0), footRRot = V(0, 0, 0),
		kneeL = V(-0.2, 0.3, 1), kneeR = V(0.2, 0.3, 1),
		handL = V(-1.15, 0.28, -1.3), handR = V(1.15, 0.28, -1.1),
		elbowL = V(-1, 0.5, 0), elbowR = V(1, 0.5, 0) }),
	F(1.1, "inout", R(0, dD + 1.1, 225), {
		hip = V(0, 0.95, -0.45), hipRot = V(15, 0, 70), chest = V(10, 0, 0), head = V(-20, 0, 0),
		footL = V(-0.5, 0.32, -0.9), footR = V(0.35, 0.45, -1.4),
		kneeL = V(-0.2, -0.5, 1), kneeR = V(0.2, -0.5, 1),
		handL = V(-0.8, 0.27, 0.7), handR = V(0.4, 0.8, 0.5) }),
	F(1.5, "inout", finalOf("TD_Double", "D"), P.Bottom),
})

local dS = Moves.Sequences.TD_Single.dDist
seq("TD_Single", {
	F(0, nil, R(0, 0, 0), P.SingleContact),
	-- встаёт с ногой (нога соперника зажата между своих ног)
	F(0.45, "inout", R(0, 0.5, 15), {
		hip = V(-0.35, 2.15, 0.15), hipRot = V(25, 0, 0), chest = V(18, 0, 0), head = V(-25, -15, 0),
		footR = V(0.25, 0.3, 0.35), kneeR = V(0.3, 0, 1), footRRot = V(0, 0, 0),
		footL = V(-0.75, 0.3, -0.5), kneeL = V(-0.4, 0, 1), footLRot = V(0, 15, 0),
		handL = AT("LowerLegR", 0.1, -0.3, 0.3, V(-0.5, 1.6, 1.2)),
		handR = AT("LowerLegR", -0.1, 0.1, 0.3, V(-0.1, 1.7, 1.2)) }),
	-- подсечка/проводка вниз
	F(0.95, "in", R(0, 1.15, 25), {
		hip = V(-0.2, 1.45, 0.4), hipRot = V(52, 0, 0), chest = V(10, 0, 0), head = V(-40, 0, 0),
		footR = V(0.45, 0.33, -0.6), kneeR = V(0.1, -0.7, 1), footRRot = V(70, 0, 0),
		footL = V(-0.6, 0.3, -1.0), kneeL = V(-0.3, -0.3, 1) }),
	F(1.25, "inout", R(-0.15, 1.5, 300), P.Top, { hip = V(-0.1, 1.4, 0.0) }),
	F(1.6, "inout", finalOf("TD_Single", "A"), P.Top),
}, {
	F(0, nil, R(0, dS, 180), P.DefCaught, { footR = V(0.5, 0.35, 0.75) }),
	-- прыгает на одной ноге, правая нога поднята
	F(0.45, "inout", R(0, dS + 0.35, 180), {
		hip = V(0.05, 2.55, -0.25), hipRot = V(-4, -10, 8), chest = V(14, 0, 0), head = V(-20, 0, 0), look = 0,
		footR = V(0.35, 1.45, 1.1), kneeR = V(0.3, 0.2, 1), footRRot = V(-20, 0, 0),
		footL = V(-0.35, 0.3, -0.3), kneeL = V(-0.3, 0, 1),
		handL = AT("Torso", -0.5, 0.6, -0.55, V(-0.4, 2.8, 1.3)),
		handR = AT("Head", 0.3, 0.1, 0.4, V(0.4, 2.9, 1.3)) }),
	F(0.95, "in", R(0, dS + 1.0, 195), {
		hip = V(0, 0.75, -0.5), hipRot = V(-55, 0, 25), chest = V(-5, 0, 0), head = V(20, 0, 0),
		footR = V(0.3, 1.1, 0.9), footL = V(-0.45, 0.35, 0.6),
		kneeL = V(-0.2, 0.4, 1), kneeR = V(0.2, 0.4, 1),
		handL = V(-1.1, 0.28, -0.9), handR = V(1.0, 0.28, -0.7),
		elbowL = V(-1, 0.5, 0), elbowR = V(1, 0.5, 0) }),
	F(1.25, "inout", R(0, dS + 1.15, 235), {
		hip = V(0, 0.95, -0.45), hipRot = V(15, 0, 70), chest = V(10, 0, 0), head = V(-20, 0, 0),
		footL = V(-0.5, 0.32, -0.9), footR = V(0.35, 0.45, -1.4),
		kneeL = V(-0.2, -0.5, 1), kneeR = V(0.2, -0.5, 1),
		handL = V(-0.8, 0.27, 0.7), handR = V(0.4, 0.8, 0.5) }),
	F(1.6, "inout", finalOf("TD_Single", "D"), P.Bottom),
})

local dH = Moves.Sequences.TD_HighCrotch.dDist
seq("TD_HighCrotch", {
	F(0, nil, R(0, 0, 0), P.HighCrotchContact),
	-- поднимает ногу и «заворачивает угол»
	F(0.4, "inout", R(-0.35, 0.6, -25), P.HighCrotchContact, {
		hip = V(-0.45, 1.75, 0.3), hipRot = V(35, -10, 0),
		footR = V(0.3, 0.3, 0.35), kneeR = V(0.3, 0, 1), footRRot = V(0, 0, 0),
		footL = V(-0.95, 0.3, -0.6) }),
	F(0.85, "in", R(-0.3, 1.3, -40), {
		hip = V(-0.3, 1.3, 0.5), hipRot = V(55, -10, 0), chest = V(10, 0, 0), head = V(-40, 0, 0),
		footR = V(0.4, 0.33, -0.6), kneeR = V(0.1, -0.7, 1), footRRot = V(70, 0, 0),
		footL = V(-0.6, 0.33, -1.0), kneeL = V(-0.3, -0.5, 1), footLRot = V(70, 0, 0) }),
	F(1.15, "inout", R(-0.2, 1.55, -70), P.Top, { hip = V(-0.1, 1.4, 0.0) }),
	F(1.5, "inout", finalOf("TD_HighCrotch", "A"), P.Top, { yaw = 270 - 360 }),
}, {
	F(0, nil, R(0, dH, 180), P.DefCaught),
	F(0.4, "inout", R(-0.2, dH + 0.35, 195), {
		hip = V(0.1, 2.5, -0.3), hipRot = V(-6, 0, -12), chest = V(15, 0, 0), head = V(-20, 0, 0), look = 0,
		footR = V(0.45, 1.2, 0.9), kneeR = V(0.4, 0.1, 1),
		footL = V(-0.35, 0.3, -0.35), kneeL = V(-0.3, 0, 1),
		handL = AT("Torso", -0.45, 0.4, 0.55, V(-0.5, 2.2, 1.2)),
		handR = AT("Torso", 0.45, 0.4, 0.55, V(0.5, 2.2, 1.2)) }),
	F(0.85, "in", R(-0.1, dH + 1.05, 215), {
		hip = V(0, 0.75, -0.5), hipRot = V(-50, 0, -30), chest = V(-5, 0, 0), head = V(20, 0, 0),
		footR = V(0.35, 1.1, 0.8), footL = V(-0.45, 0.35, 0.5),
		kneeL = V(-0.2, 0.4, 1), kneeR = V(0.2, 0.4, 1),
		handL = V(-1.1, 0.28, -0.8), handR = V(1.05, 0.28, -0.9),
		elbowL = V(-1, 0.5, 0), elbowR = V(1, 0.5, 0) }),
	F(1.15, "inout", R(0, dH + 1.2, 245), {
		hip = V(0, 0.95, -0.45), hipRot = V(15, 0, -70), chest = V(10, 0, 0), head = V(-20, 0, 0),
		footL = V(-0.35, 0.45, -1.4), footR = V(0.5, 0.32, -0.9),
		kneeL = V(-0.2, -0.5, 1), kneeR = V(0.2, -0.5, 1),
		handL = V(-0.4, 0.8, 0.5), handR = V(0.8, 0.27, 0.7) }),
	F(1.5, "inout", finalOf("TD_HighCrotch", "D"), P.Bottom),
})

-- Проход зачищен спроулом: атакующий прижат вниз, защитник сверху
local dSp = Moves.Sequences.Stuffed_Sprawl.dDist
local StuckLow = {
	hip = V(0, 1.15, 0.25), hipRot = V(62, 0, 0), chest = V(18, 0, 0), head = V(-5, 0, 0), look = 0,
	footR = V(0.45, 0.33, -1.0), kneeR = V(0.1, -0.8, 0.8), footRRot = V(70, 0, 0),
	footL = V(-0.55, 0.33, -1.15), kneeL = V(-0.1, -0.8, 0.8), footLRot = V(70, 0, 0),
	handL = AT("LowerLegR", 0.1, -0.1, 0.35, V(-0.6, 0.6, 1.8)),
	handR = AT("LowerLegL", -0.1, -0.1, 0.35, V(0.6, 0.6, 1.8)),
	elbowL = V(-1, 0, 0), elbowR = V(1, 0, 0),
}
Anims.Poses.StuckLow = StuckLow
local SprawlOnTop = merge(P.SprawlFull, {
	hip = V(0, 1.15, -1.55), hipRot = V(70, 0, 0), chest = V(6, 0, 0),
	handL = AT("Torso", -0.6, 0.0, 0.6, V(-0.75, 1.0, 1.0)),
	handR = AT("Torso", 0.6, -0.3, 0.6, V(0.75, 1.0, 1.0)),
})
Anims.Poses.SprawlOnTop = SprawlOnTop

local STANCE_KEYS = {}
for _, k in ipairs(ALL) do
	STANCE_KEYS[k] = P.Stance[k]
end

seq("Stuffed_Sprawl", {
	F(0, nil, R(0, 0, 0), P.DoubleContact),
	F(0.16, "snap", R(0, 0, 0), StuckLow),
	F(0.8, "lin", R(0, 0, 0), StuckLow),
	F(1.1, "inout", finalOf("Stuffed_Sprawl", "A"), STANCE_KEYS),
}, {
	F(0, nil, R(0, dSp, 180), P.SprawlFull),
	F(0.16, "snap", R(0, dSp + 0.35, 180), SprawlOnTop),
	F(0.8, "lin", R(0, dSp + 0.35, 180), SprawlOnTop),
	F(1.1, "inout", finalOf("Stuffed_Sprawl", "D"), STANCE_KEYS),
})

local dB = Moves.Sequences.Stuffed_Block.dDist
local BlockedLow = merge(StuckLow, {
	hip = V(0, 1.3, 0.15), hipRot = V(55, 0, 0), chest = V(22, 0, 0), head = V(15, 0, 0),
	handL = AT("LowerLegR", 0.1, -0.35, 0.3, V(-0.6, 0.6, 1.6)),
	handR = AT("LowerLegL", -0.1, -0.35, 0.3, V(0.6, 0.6, 1.6)),
})
local BlockOnHead = merge(P.DownblockFull, {
	handL = AT("Head", -0.35, 0.35, 0.1, V(-0.45, 1.55, 1.45)),
	handR = AT("Torso", 0.5, 0.6, 0.4, V(0.45, 1.55, 1.45)),
})
seq("Stuffed_Block", {
	F(0, nil, R(0, 0, 0), P.SingleContact),
	F(0.14, "snap", R(0, -0.1, 0), BlockedLow),
	F(0.6, "lin", R(0, -0.1, 0), BlockedLow),
	F(0.9, "inout", finalOf("Stuffed_Block", "A"), STANCE_KEYS),
}, {
	F(0, nil, R(0, dB, 180), P.DownblockFull),
	F(0.14, "snap", R(0, dB + 0.2, 180), BlockOnHead),
	F(0.6, "lin", R(0, dB + 0.2, 180), BlockOnHead),
	F(0.9, "inout", finalOf("Stuffed_Block", "D"), STANCE_KEYS),
})

-- Заход за спину после спроула (защитник набирает 3 очка)
local dG = Moves.Sequences.GoBehind.dDist
seq("GoBehind", {
	F(0, nil, R(0, 0, 0), StuckLow),
	F(0.4, "inout", R(0, 0, 0), StuckLow, { head = V(-30, -20, 0) }),
	F(1.05, "inout", finalOf("GoBehind", "A"), P.Bottom),
}, {
	F(0, nil, R(0, dG, 180), SprawlOnTop),
	F(0.35, "inout", R(1.25, 1.45, 135), {
		hip = V(0, 1.35, -0.6), hipRot = V(55, 0, 0), chest = V(15, 0, 0), head = V(-40, 0, 0), look = 0,
		footL = V(-0.7, 0.3, -1.6), footR = V(0.6, 0.3, -1.1),
		kneeL = V(-0.3, -0.4, 1), kneeR = V(0.3, -0.4, 1),
		footLRot = V(40, 0, 0), footRRot = V(40, 0, 0),
		handL = AT("Torso", 0.0, 0.3, 0.55, V(-0.6, 1.4, 0.9)),
		handR = AT("Torso", 0.75, 0.0, 0.1, V(0.6, 1.4, 0.9)) }),
	F(0.7, "inout", R(1.7, 0.4, 60), {
		hip = V(0, 1.4, -0.3), hipRot = V(45, 20, 0), chest = V(20, 10, 0), head = V(-35, 0, 0),
		footL = V(-0.7, 0.3, -1.3), footR = V(0.6, 0.3, -0.4),
		kneeL = V(-0.3, -0.4, 1), kneeR = V(0.3, 0, 1),
		footLRot = V(40, 0, 0), footRRot = V(0, 0, 0),
		handL = AT("Torso", 0.3, -0.4, 0.55, V(-0.9, 1.6, 0.6)),
		handR = AT("Torso", 0.9, -0.2, 0.0, V(-0.3, 1.5, 0.9)) }),
	F(1.05, "inout", finalOf("GoBehind", "D"), P.Top),
})

return Anims
