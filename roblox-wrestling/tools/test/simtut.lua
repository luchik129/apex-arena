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
local SRC2 = SRC_DIR
makeModule(Server, "Tutorial", SRC2 .. "/server/Tutorial.lua")
m.botLevel = 1
m:TutStart(B)
local Tut = require(Server.Tutorial)
local dt = 1 / 60
local held = {}
local function press(s) if not held[s] then m:HandleInput(B, "P", s, SIM_T); held[s] = true end end
local function release(s) if held[s] then m:HandleInput(B, "R", s, SIM_T); held[s] = nil end end
local function tap(s) release(s); press(s); release(s) end
local lastStep, stepT = 0, 0
local nextTap = 0
for step = 1, math.floor((SIM_SECONDS or 240) / dt) do
  SIM_T = SIM_T + dt
  local tut = m.tut
  if tut and tut.step ~= lastStep then
    lastStep = tut.step; stepT = SIM_T
    print(string.format("%7.2f STEP %d %s  state=%s", SIM_T, tut.step, Tut.Steps[tut.step].id, m.state))
    for s in pairs(held) do release(s) end
  end
  local id = tut and Tut.Steps[tut.step] and Tut.Steps[tut.step].id
  if not B.root._p.Anchored and m.state == "Neutral" then
    local d = (A.root.Position - B.root.Position); d = Vector3.new(d.X, 0, d.Z)
    if B.shot and SIM_T > B.shot.t0 + B.shot.windup and d.Magnitude > 1.9 then B.hum:Move(d.Unit); B.hum.WalkSpeed = 22
    elseif d.Magnitude > 3.6 then B.hum:Move(d.Unit); B.hum.WalkSpeed = 6 else B.hum:Move(Vector3.zero) end
  end
  if id and SIM_T > nextTap then
    nextTap = SIM_T + 0.7
    if id == "tie" then tap("H")
    elseif id == "shoot" then if B.grip == "Collar" then tap("S") else tap("H") end
    elseif id == "drive" then press("S"); if math.random() < 0.3 then tap("A"); press("S") end
    elseif id == "ride" or id == "turn" then press("S"); tap("A"); press("S")
    elseif id == "fake" then if (B.fakeOpening or 0) > SIM_T then tap("S") else tap("A") end
    elseif id == "bottom" then press("S"); tap("A"); press("S")
    end
  end
  if id == "defend" and A.shot and not B.defense then
    local c = A.shot.contact
    if SIM_T >= c - 0.2 then tap("S") end
  end
  m:Update(dt)
  physicsStep(dt)
end
for _, ev in ipairs(LOG) do
  if ev.type == "Fx" and TRACE then print(string.format("%7.2f Fx %s", ev._t or 0, tostring(ev.text))) end
end
print("final tut", m.tut and m.tut.step or "none", "state", m.state, "score", m.score.A, m.score.B, "TutStep attr", m.folder:GetAttribute("TutStep"))
