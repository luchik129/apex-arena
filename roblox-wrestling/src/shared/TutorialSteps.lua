--!nonstrict
-- Шаги обучения (общие для сервера и клиента).
-- В тексте {S} {A} {H} {MOVE} — клиент подставит названия кнопок своего устройства
-- (ПК: SPACE / Q / E / WASD, геймпад: A / X / Y, телефон: DOWN / MOVE / HANDS / левый стик).
-- where: где должен идти шаг ("Neutral" — в стойке, "Top"/"Bottom" — партер, "Leg" — на ноге)
local Steps = {
	{ id = "move", where = "Neutral", slot = nil,
		title = "WALK UP TO HIM", text = "Move with {MOVE}. Get close to your opponent." },
	{ id = "tie", where = "Neutral", slot = "H",
		title = "GRAB HIS NECK", text = "Close to him, press {H} to grab his neck (collar tie). What your hands hold decides your shot." },
	{ id = "shoot", where = "Neutral", slot = "S",
		title = "SHOOT!", text = "Holding his neck, press {S} — you drop down into a HIGH CROTCH." },
	{ id = "drive", where = "Leg", slot = "S",
		title = "FINISH THE TAKEDOWN", text = "HOLD {S} or push forward ({MOVE}) to drive. Tap {A} when the white marker is in your GREEN zone (gold = PERFECT)." },
	{ id = "ride", where = "Top", slot = "A",
		title = "YOU'RE ON TOP", text = "HOLD {S} or push forward ({MOVE}) to ride. Tap {A} to break him down flat." },
	{ id = "turn", where = "Top", slot = "A",
		title = "TURN HIM OVER", text = "Tap {A} for a HALF NELSON, then HOLD {S} to put his shoulders down." },
	{ id = "defend", where = "Neutral", slot = "S",
		title = "STOP HIS SHOT", text = "He will shoot (slowly). The moment he drops — press {S} to sprawl. Watch the ring on the button." },
	{ id = "fake", where = "Neutral", slot = "A",
		title = "FAKE HIM OUT", text = "Tap {A} to fake a shot. He'll bite — then shoot right away with {S}." },
	{ id = "bottom", where = "Bottom", slot = "A",
		title = "ESCAPE FROM BOTTOM", text = "HOLD {S} to keep your base. Tap {A} to STAND UP, then {A} again to cut his hands." },
	{ id = "done", where = nil, slot = nil,
		title = "YOU'RE READY!", text = "That's folkstyle. Score more than him in 3 periods — or pin him. Match starts now!" },
}

return Steps
