-- Simulate a match: bot vs bot, plus a fake player spamming inputs.
local SRC = SRC_DIR
local RS = game:GetService("ReplicatedStorage")
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do
  makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua")
end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do
  makeModule(Server, n, SRC .. "/server/" .. n .. ".lua")
end
loadAssets(Shared)
local Match = require(Server.Match)
local CF = require(Server.CharacterFactory)
local Config = require(Shared.Config)

math.randomseed(SEED or 7)
local m = Match.new(1, CFrame.new(0, 0.4, 0))
-- two bots
local function bot(name)
  local model = CF.Make(name); model.Parent = workspace
  return m:AddWrestler(model, nil, true)
end
local A = bot("BotA")
local B
if WITH_PLAYER then
  local model = CF.Make("Player1"); model.Parent = workspace
  local plr = { DisplayName = "P1", UserId = 5 }
  B = m:AddWrestler(model, plr, false)
else
  B = bot("BotB")
end
m.botLevel = LEVEL or 2

local dt = 1 / 60
local actions = { "S", "A", "H" }
local heldP = {}
for step = 1, math.floor((SIM_SECONDS or 240) / dt) do
  SIM_T = SIM_T + dt
  if WITH_PLAYER and math.random() < 0.04 then
    local s = actions[math.random(#actions)]
    if heldP[s] then m:HandleInput(B, "R", s, SIM_T); heldP[s] = nil
    else m:HandleInput(B, "P", s, SIM_T - math.random() * 0.1); heldP[s] = true end
  end
  if WITH_PLAYER and not B.root._p.Anchored then
    -- player walks toward the bot a bit
    local d = (A.root.Position - B.root.Position); d = Vector3.new(d.X, 0, d.Z)
    if d.Magnitude > 4 then B.hum:Move(d.Unit); B.hum.WalkSpeed = 6 else B.hum:Move(Vector3.zero) end
  end
  m:Update(dt)
  physicsStep(dt)
end

if TRACE then
  for _, ev in ipairs(LOG) do
    if ev.type == "Fx" or ev.type == "Pos" or ev.type == "Sub" then
      print(string.format("%7.2f %-4s %-9s %s %s", ev._t or 0, ev.type, tostring(ev.state or ev.sub or ""), tostring(ev.text or ev.move or ""), ev.w and ev.w.Name or ""))
    end
  end
end
local counts = {}
for _, ev in ipairs(LOG) do
  local k = ev.type .. ((type(ev.a) == "string") and (":" .. ev.a) or "") .. (ev.name and (":" .. ev.name) or "") .. (ev.text and (":" .. ev.text) or "") .. ((ev.type == "Mv" and ev.q) and ("@" .. ev.q) or "")
  if ev.type == "Mv" and ev.q then counts["Q:" .. ev.q] = (counts["Q:" .. ev.q] or 0) + 1 end
  counts[k] = (counts[k] or 0) + 1
end
local keys = {}
for k in pairs(counts) do keys[#keys + 1] = k end
table.sort(keys)
for _, k in ipairs(keys) do print(string.format("%-40s %d", k, counts[k])) end
print("score", m.score.A, m.score.B, "adv", m.adv, "state", m.state, "period", m.period, "clock", m.clockLeft, "stam", A.stamina, B.stamina)
