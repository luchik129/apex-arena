--!nonstrict
-- Рейтинг (Эло) и ранги в стиле школьной борьбы США.
-- Старт 1000. Первые матчи (калибровка) двигают рейтинг сильнее, потом спокойнее.
-- Победа туше / тех. фоллом весит чуть больше, чем по очкам.
local Ranks = {}

Ranks.Start = 1000
Ranks.Placement = 10 -- столько первых рейтинговых матчей — «калибровка» (K больше)
Ranks.KPlacement = 40
Ranks.K = 28
Ranks.DominantBonus = 1.15 -- туше / тех. фолл / крупная победа

Ranks.Tiers = {
	{ min = -math.huge, name = "JV", color = Color3.fromRGB(150, 120, 96) },
	{ min = 900, name = "VARSITY", color = Color3.fromRGB(176, 182, 190) },
	{ min = 1100, name = "CONFERENCE", color = Color3.fromRGB(110, 170, 220) },
	{ min = 1300, name = "DISTRICT", color = Color3.fromRGB(96, 190, 140) },
	{ min = 1500, name = "REGIONAL", color = Color3.fromRGB(226, 180, 80) },
	{ min = 1700, name = "STATE PLACER", color = Color3.fromRGB(230, 120, 90) },
	{ min = 1900, name = "STATE CHAMP", color = Color3.fromRGB(240, 210, 110) },
}

function Ranks.Tier(rating)
	rating = rating or Ranks.Start
	local idx = 1
	for i, t in ipairs(Ranks.Tiers) do
		if rating >= t.min then
			idx = i
		end
	end
	return Ranks.Tiers[idx], idx, Ranks.Tiers[idx + 1]
end

-- Ожидаемый результат A против B
function Ranks.Expected(ra, rb)
	return 1 / (1 + 10 ^ ((rb - ra) / 400))
end

-- Изменение рейтинга обоих. how — "FALL", "TECH FALL", "MAJOR", "DECISION", "FORFEIT"
function Ranks.Delta(winR, loseR, winMatches, loseMatches, how)
	local e = Ranks.Expected(winR, loseR)
	local kw = (winMatches or 99) < Ranks.Placement and Ranks.KPlacement or Ranks.K
	local kl = (loseMatches or 99) < Ranks.Placement and Ranks.KPlacement or Ranks.K
	local mult = (how == "FALL" or how == "TECH FALL" or how == "MAJOR") and Ranks.DominantBonus or 1
	local up = math.max(1, math.floor(kw * (1 - e) * mult + 0.5))
	local down = math.max(1, math.floor(kl * (1 - e) * mult + 0.5))
	return up, -down
end

-- В каком зале рейтинговый матч: чем выше уровень, тем серьёзнее арена
function Ranks.Venue(avgRating)
	if avgRating >= 1500 then
		return "state"
	elseif avgRating >= 1100 then
		return "district"
	end
	return "gym"
end

function Ranks.Label(rating)
	local t = Ranks.Tier(rating)
	return t.name .. " · " .. tostring(math.floor(rating + 0.5))
end

return Ranks
