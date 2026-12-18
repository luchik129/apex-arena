--!nonstrict
-- Ползунок тайминга в позициях (нога, захват головы, партер, спина).
--
-- По полоске ходит бегунок «туда-обратно». На полоске две зоны: зона верхнего/атакующего (o)
-- и зона нижнего/защитника (d). Тап своего приёма, пока бегунок в твоей зоне, — приём проходит;
-- в узкой золотой середине зоны — PERFECT (сильнее и дешевле). Мимо — промах, и твоя зона на пару
-- секунд сужается (против спама).
--
-- Всё подстраивается под ситуацию (сервер пересчитывает и рассылает «спеку»):
--  * ширина твоей зоны растёт, когда соперник выдохся, и падает, когда выдохся ты
--    (как в грэпплинге UFC: уставшему труднее защищаться);
--  * кто ведёт по шкале момента — тому зона чуть шире (инерция позиции);
--  * если соперник ничего не держит (пассивен) — твоя зона шире, если держит контр-хват — уже;
--  * скорость бегунка своя у каждой позиции (партер — спокойнее, спина — судорожно), растёт
--    в развязке (шкала у края) и в конце периода;
--  * зоны прыгают на новое место после каждой попытки и сами по себе каждые 2–3,5 прохода
--    (как skill check в Dead by Daylight — не выучить наизусть);
--  * усталость даёт «дрожь» бегунка.
--
-- Синхронизация: бегунок — детерминированная функция серверного времени и спеки, поэтому клиент
-- рисует ровно то, что сервер засчитает (нажатие приходит с меткой времени). Новая спека начинает
-- действовать через Lead секунд после отправки — успевает дойти до клиента.
local Slider = {}

local FIELDS = { "f", "p", "v", "wb", "oc", "ow", "op", "dc", "dw", "dp" }

-- Фаза бегунка (в «проходах»: 0..1 — слева направо, 1..2 — обратно)
function Slider.Phase(spec, t)
	local dt = t - spec.f
	return spec.p + dt * spec.v + (spec.wb or 0) * math.sin(dt * 5.3) * 0.5 + (spec.wb or 0) * math.sin(dt * 11.9) * 0.25
end

-- Положение бегунка 0..1 (у краёв чуть замедляется — как живое качание)
function Slider.Pos(spec, t)
	local u = Slider.Phase(spec, t) % 2
	local tri = (u < 1) and u or (2 - u)
	return tri * 0.55 + 0.45 * (1 - math.cos(math.pi * tri)) * 0.5
end

-- Направление движения: +1 вправо, -1 влево
function Slider.Dir(spec, t)
	local u = Slider.Phase(spec, t) % 2
	return (u < 1) and 1 or -1
end

-- Попадание роли в свою зону: "perfect" | "good" | nil
function Slider.Hit(spec, t, role)
	if not spec then
		return nil
	end
	local x = Slider.Pos(spec, t)
	local c, w, pw
	if role == "o" then
		c, w, pw = spec.oc, spec.ow, spec.op
	else
		c, w, pw = spec.dc, spec.dw, spec.dp
	end
	local d = math.abs(x - c)
	if d <= pw * 0.5 then
		return "perfect"
	elseif d <= w * 0.5 then
		return "good"
	end
	return nil
end

-- «Наклон» -1..1: +1 — бегунок в зоне o, -1 — в зоне d (для качания корпусов и бота)
function Slider.Lean(spec, t)
	if not spec then
		return 0
	end
	local x = Slider.Pos(spec, t)
	local function near(c, w)
		local d = math.abs(x - c) / math.max(w * 0.5, 0.01)
		return math.clamp(1.6 - d, 0, 1)
	end
	return near(spec.oc, spec.ow) - near(spec.dc, spec.dw)
end

-- Через сколько секунд бегунок войдёт в зону роли (для бота; nil — не скоро)
function Slider.TimeToZone(spec, t, role, horizon)
	horizon = horizon or 1.2
	local step = 0.02
	local tt = 0
	while tt <= horizon do
		if Slider.Hit(spec, t + tt, role) then
			return tt
		end
		tt = tt + step
	end
	return nil
end

function Slider.Pack(spec)
	local out = {}
	for i, k in ipairs(FIELDS) do
		local v = spec[k] or 0
		out[i] = (k == "f") and string.format("%.3f", v) or string.format("%.4f", v)
	end
	return table.concat(out, ",")
end

function Slider.Unpack(s)
	if type(s) ~= "string" or s == "" then
		return nil
	end
	local spec, i = {}, 0
	for num in string.gmatch(s, "[^,]+") do
		i = i + 1
		local k = FIELDS[i]
		if not k then
			break
		end
		spec[k] = tonumber(num) or 0
	end
	if i < #FIELDS then
		return nil
	end
	return spec
end

-- Какая спека действует в момент t (новая начинает работать с f)
function Slider.At(cur, prev, t)
	if cur and prev and t < cur.f then
		return prev
	end
	return cur
end

-- Клиент: спека из атрибута папки матча (с памятью о предыдущей — она действует до f новой)
local cache = setmetatable({}, { __mode = "k" })
function Slider.FromFolder(folder, t)
	if not folder then
		return nil
	end
	local str = folder:GetAttribute("Slider") or ""
	local c = cache[folder]
	if not c then
		c = {}
		cache[folder] = c
	end
	if str ~= c.s then
		c.prev = c.cur
		c.cur = Slider.Unpack(str)
		c.s = str
	end
	return Slider.At(c.cur, c.prev, t)
end

return Slider
