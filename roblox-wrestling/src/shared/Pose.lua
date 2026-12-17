--!nonstrict
-- Позы и ключевые кадры.
-- Поза = таблица параметров (см. Rig.Solve). Анимация = список ключевых кадров
-- { t = время, e = "сглаживание", <параметры> }. Параметр, не указанный в кадре,
-- держит значение из предыдущего кадра; в первом кадре — берётся из базовой стойки (BASE).
-- Цели рук/ног могут быть:
--   Vector3 (x, y, f) относительно корня борца, или
--   { part = "UpperLegR", o = Vector3 } — точка на части тела СОПЕРНИКА (локальные оси Roblox).

local Pose = {}

local V = Vector3.new

Pose.BASE = { base = true }

-- Типы параметров
Pose.Kinds = {
	hip = "v3", hipRot = "v3", chest = "v3", head = "v3",
	look = "num",
	footL = "pos", footR = "pos", handL = "pos", handR = "pos",
	footLRot = "v3", footRRot = "v3",
	kneeL = "v3", kneeR = "v3", elbowL = "v3", elbowR = "v3",
	root = "v3", yaw = "num", -- только для парных связок (относительно «якоря»)
}

-- Базовая борцовская стойка (правая нога впереди)
function Pose.Stance()
	return {
		hip = V(0, 2.2, -0.2),
		hipRot = V(30, 12, 0),
		chest = V(16, -9, 0),
		head = V(-40, -3, 0),
		look = 0.85,
		footL = V(-0.8, 0.3, -0.62),
		footR = V(0.6, 0.3, 0.55),
		footLRot = V(0, 28, 0),
		footRRot = V(0, 6, 0),
		kneeL = V(-0.45, 0, 1),
		kneeR = V(0.3, 0, 1),
		handL = V(-0.62, 2.75, 1.6),
		handR = V(0.32, 2.65, 1.75),
		elbowL = V(-1, -0.9, -0.3),
		elbowR = V(1, -0.9, -0.3),
	}
end

local function copy(t)
	local r = {}
	for k, v in pairs(t) do
		r[k] = v
	end
	return r
end
Pose.Copy = copy

-- Подготовить анимацию: отсортировать кадры и протянуть значения вперёд
function Pose.Compile(anim)
	if anim.compiled then
		return anim
	end
	table.sort(anim.frames, function(a, b)
		return a.t < b.t
	end)
	local keys = {}
	for _, f in ipairs(anim.frames) do
		for k in pairs(f) do
			if Pose.Kinds[k] then
				keys[k] = true
			end
		end
	end
	local prev = {}
	for k in pairs(keys) do
		prev[k] = Pose.BASE
	end
	for _, f in ipairs(anim.frames) do
		for k in pairs(keys) do
			if f[k] == nil then
				f[k] = prev[k]
			end
			prev[k] = f[k]
		end
	end
	anim.keys = keys
	anim.dur = anim.dur or anim.frames[#anim.frames].t
	anim.compiled = true
	return anim
end

local function ease(e, a)
	if e == "lin" then
		return a
	elseif e == "in" then
		return a * a
	elseif e == "out" then
		return 1 - (1 - a) * (1 - a)
	elseif e == "snap" then
		return 1 - (1 - a) ^ 3
	elseif e == "hold" then
		return 0
	end
	return a * a * (3 - 2 * a) -- inout (smoothstep)
end
Pose.Ease = ease

local function lerp(a, b, w)
	if type(a) == "number" then
		return a + (b - a) * w
	end
	return a:Lerp(b, w)
end
Pose.Lerp = lerp

-- Перевести значение параметра «pos» в мировую точку
function Pose.ToWorld(value, rootCF, opp, fallbackWorld)
	if typeof(value) == "Vector3" then
		return rootCF * V(value.X, value.Y, -value.Z)
	end
	if type(value) == "table" and value.part then
		if opp and opp[value.part] then
			return opp[value.part] * (value.o or Vector3.zero)
		end
		if value.fb then
			return rootCF * V(value.fb.X, value.fb.Y, -value.fb.Z)
		end
	end
	return fallbackWorld
end

-- Значение параметра k в кадре f (BASE -> базовая поза)
local function frameValue(f, k, base)
	local v = f[k]
	if v == Pose.BASE then
		return base[k]
	end
	return v
end

-- Сэмпл анимации во время t.
-- base — текущая базовая поза (уже с мировыми pos), rootCF — корень, opp — CFrame частей соперника.
-- Возвращает таблицу только тех параметров, что анимирует клип (pos — мировые).
function Pose.Sample(anim, t, base, rootCF, opp, out)
	out = out or {}
	local frames = anim.frames
	local n = #frames
	local i = 1
	while i < n and frames[i + 1].t <= t do
		i = i + 1
	end
	local f0 = frames[i]
	local f1 = frames[math.min(i + 1, n)]
	local a = 0
	if f1 ~= f0 and f1.t > f0.t then
		a = math.clamp((t - f0.t) / (f1.t - f0.t), 0, 1)
		a = ease(f1.e, a)
	end
	for k in pairs(anim.keys) do
		local kind = Pose.Kinds[k]
		local v0 = frameValue(f0, k, base)
		local v1 = frameValue(f1, k, base)
		if kind == "pos" then
			if f0[k] ~= Pose.BASE then
				v0 = Pose.ToWorld(v0, rootCF, opp, base[k])
			end
			if f1[k] ~= Pose.BASE then
				v1 = Pose.ToWorld(v1, rootCF, opp, base[k])
			end
		end
		if v0 == nil then
			v0 = v1
		end
		if v1 == nil then
			v1 = v0
		end
		if v0 ~= nil then
			out[k] = lerp(v0, v1, a)
		end
	end
	return out
end

-- Смешать: base <- over с весом w (только параметры из over)
function Pose.Blend(base, over, w, out)
	out = out or copy(base)
	for k, v in pairs(over) do
		local b = base[k]
		if b == nil or w >= 1 then
			out[k] = v
		elseif w > 0 then
			out[k] = lerp(b, v, w)
		end
	end
	return out
end

-- Привести локальные pos базовой позы к мировым (в т.ч. точки на сопернике)
function Pose.Worldify(pose, rootCF, opp)
	for k, kind in pairs(Pose.Kinds) do
		if kind == "pos" then
			local v = pose[k]
			if typeof(v) == "Vector3" then
				pose[k] = rootCF * V(v.X, v.Y, -v.Z)
			elseif type(v) == "table" then
				pose[k] = Pose.ToWorld(v, rootCF, opp, nil) or (rootCF * V(0, 2.5, -1.5))
			end
		end
	end
	return pose
end

return Pose
