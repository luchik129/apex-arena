-- Дерево инстансов офлайн-мока -> JSON-модель Rojo (*.model.json).
-- Берём только свойства Roblox (с заглавной буквы); ссылки (PrimaryPart, Part0, Part1, Adornee)
-- пишем через атрибуты Rojo_Id / Rojo_Target_<свойство>.
local SKIP = { ClassName = true, Name = true, Parent = true, Destroyed = true }

local function num(x)
	if x ~= x or x == math.huge or x == -math.huge then
		return "0"
	end
	if x == math.floor(x) and math.abs(x) < 1e15 then
		return string.format("%d", x)
	end
	local s = string.format("%.9g", x)
	return s
end

local function str(s)
	return '"' .. s:gsub('[%c"\\]', function(c)
		if c == '"' then
			return '\\"'
		elseif c == "\\" then
			return "\\\\"
		elseif c == "\n" then
			return "\\n"
		end
		return string.format("\\u%04x", c:byte())
	end) .. '"'
end

local function arr(t)
	local o = {}
	for i, v in ipairs(t) do
		o[i] = num(v)
	end
	return "[" .. table.concat(o, ",") .. "]"
end

return function(root)
	local ids, nextId = {}, 0
	local function idOf(inst)
		if not ids[inst] then
			nextId = nextId + 1
			ids[inst] = "r" .. nextId
		end
		return ids[inst]
	end
	-- первый проход: кто на кого ссылается
	local function scan(o)
		for k, v in pairs(o._p) do
			if type(v) == "table" and rawget(v, "_p") and not SKIP[k] then
				idOf(v)
			end
		end
		for _, c in ipairs(o._c) do
			scan(c)
		end
	end
	scan(root)

	local unknown = {}
	local function value(v, key, cls)
		local t = type(v)
		if t == "boolean" then
			return tostring(v)
		elseif t == "number" then
			return num(v)
		elseif t == "string" then
			return str(v)
		elseif t ~= "table" then
			return nil
		end
		if rawget(v, "__enum") then
			return str(tostring(rawget(v, "__enum")):match("[^.]+$"))
		end
		local tt = rawget(v, "__t")
		if tt == "Vector3" then
			return arr({ v[1], v[2], v[3] })
		elseif tt == "CFrame" then
			local m, p = v.m, v.p
			return string.format('{"CFrame":{"position":%s,"orientation":[%s,%s,%s]}}', arr(p),
				arr({ m[1], m[2], m[3] }), arr({ m[4], m[5], m[6] }), arr({ m[7], m[8], m[9] }))
		end
		if type(rawget(v, "R")) == "number" and type(rawget(v, "G")) == "number" then
			return arr({ v.R, v.G, v.B })
		end
		local x, y = rawget(v, "X"), rawget(v, "Y")
		if type(x) == "table" and type(y) == "table" and x.Scale then
			return string.format('{"UDim2":[[%s,%s],[%s,%s]]}', num(x.Scale), num(x.Offset), num(y.Scale), num(y.Offset))
		end
		if type(x) == "number" and type(y) == "number" then
			return arr({ x, y })
		end
		if rawget(v, "Scale") and rawget(v, "Offset") then
			return string.format('{"UDim":[%s,%s]}', num(v.Scale), num(v.Offset))
		end
		unknown[cls .. "." .. key] = true
		return nil
	end

	local function node(o, indent)
		local p = o._p
		local props, attrs, tags = {}, {}, {}
		local keys = {}
		for k in pairs(p) do
			keys[#keys + 1] = k
		end
		table.sort(keys)
		for _, k in ipairs(keys) do
			local v = p[k]
			if not SKIP[k] and k:match("^[A-Z]") then
				if type(v) == "table" and rawget(v, "_p") then
					attrs[#attrs + 1] = str("Rojo_Target_" .. k) .. ":" .. str(idOf(v))
				elseif type(v) ~= "function" and not (type(v) == "table" and rawget(v, "fns")) then
					local s = value(v, k, p.ClassName)
					if s then
						props[#props + 1] = str(k) .. ":" .. s
					end
				end
			end
		end
		local akeys = {}
		for k in pairs(o._attr) do
			akeys[#akeys + 1] = k
		end
		table.sort(akeys)
		for _, k in ipairs(akeys) do
			local v = o._attr[k]
			local tag = k:match("^__tag_(.+)")
			if tag then
				tags[#tags + 1] = str(tag)
			elseif v ~= nil then
				local s = value(v, k, "attr")
				if s then
					attrs[#attrs + 1] = str(k) .. ":" .. s
				end
			end
		end
		if ids[o] then
			attrs[#attrs + 1] = str("Rojo_Id") .. ":" .. str(ids[o])
		end
		if #tags > 0 then
			props[#props + 1] = '"Tags":[' .. table.concat(tags, ",") .. "]"
		end
		local out = { "{", '"name":' .. str(p.Name), ',"className":' .. str(p.ClassName) }
		if #props > 0 then
			out[#out + 1] = ',"properties":{' .. table.concat(props, ",") .. "}"
		end
		if #attrs > 0 then
			out[#out + 1] = ',"attributes":{' .. table.concat(attrs, ",") .. "}"
		end
		if #o._c > 0 then
			local ch = {}
			for i, c in ipairs(o._c) do
				ch[i] = node(c, indent .. " ")
			end
			out[#out + 1] = ',"children":[\n' .. indent .. table.concat(ch, ",\n" .. indent) .. "]"
		end
		out[#out + 1] = "}"
		return table.concat(out)
	end

	local json = node(root, "")
	local u = {}
	for k in pairs(unknown) do
		u[#u + 1] = k
	end
	table.sort(u)
	return json, u
end
