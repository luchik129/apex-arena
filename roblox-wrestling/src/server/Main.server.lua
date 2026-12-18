--!nonstrict
-- Точка входа сервера. Вся логика мультиплеера — в Game.lua (лобби, очередь, матчи, рейтинг),
-- борьба на ковре — в Match.lua и его модулях.
local RunService = game:GetService("RunService")

local Game = require(script.Parent.Game)

Game.Start()

RunService.Heartbeat:Connect(function(dt)
	Game.Update(dt)
end)
