-- WASD (Config.Push): удержание направлением, ширина зоны, подписи причин, проход «с угла», отход назад.
local SRC = SRC_DIR
local RS = game:GetService("ReplicatedStorage")
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do makeModule(Server, n, SRC .. "/server/" .. n .. ".lua") end
loadAssets(Shared)
local Match = require(Server.Match); local CF = require(Server.CharacterFactory); local Config = require(Shared.Config)
math.randomseed(SEED or 3)
local function check(c, msg) if not c then ERRORS = ERRORS + 1; print("CHECK FAILED:", msg) else print("ok:", msg) end end
local m = Match.new(1, CFrame.new(0, 0.4, 0))
local bm = CF.Make("Bot"); bm.Parent = workspace; local A = m:AddWrestler(bm, nil, true)
local pm = CF.Make("P"); pm.Parent = workspace
local B = m:AddWrestler(pm, { DisplayName = "P", UserId = 7 }, false)
m.botLevel = 1
local dt = 1 / 60
local botBrain = A.bot
A.bot = nil -- в части 1 бот стоит, чтобы его проход не мешал
local function step(sec) for _ = 1, math.floor(sec / dt) do SIM_T = SIM_T + dt; m:Update(dt); physicsStep(dt) end end
step(4)
check(m.state == "Neutral", "neutral after start: " .. tostring(m.state))
-- 1) neutral: walk in range, circle (A/D), then shoot => angle
for _ = 1, 240 do
  local d = A.root.Position - B.root.Position; d = Vector3.new(d.X, 0, d.Z)
  if d.Magnitude > 4.6 then B.hum:Move(d.Unit); B.hum.WalkSpeed = 8 else B.hum:Move(Vector3.zero); break end
  step(dt)
end
m:HandleInput(B, "Push", 0, 1)
step(0.2)
local shotT = SIM_T
m:HandleInput(B, "P", "S", SIM_T)
check(B.shot and B.shot.angle == true, "shot right after circling is from an angle")
local withAngle = B.shot and m:DefWindowScale(B, A, B.shot)
if B.shot then
  local s2 = {}; for k, v in pairs(B.shot) do s2[k] = v end; s2.angle = false
  check(withAngle < m:DefWindowScale(B, A, s2), string.format("angle narrows his defense window: %.2f < %.2f", withAngle, m:DefWindowScale(B, A, s2)))
end
m:HandleInput(B, "R", "S", SIM_T); m:HandleInput(B, "Push", 0, 0)
A.bot = botBrain
-- 2) find a Leg position with the player in it
local t0 = SIM_T
while m.state ~= "Leg" and SIM_T - t0 < 120 do
  if m.state == "Neutral" and not B.shot and math.random() < 0.05 then m:HandleInput(B, "P", "S", SIM_T); m:HandleInput(B, "R", "S", SIM_T + 0.01) end
  step(0.1)
end
check(m.state == "Leg", "reached a leg position")
if m.state == "Leg" then
  local role = m:RoleOf(B)
  local want = (Config.Push.Leg[role] == "F") and 1 or -1
  m:HandleInput(B, "Push", 0, 0)
  local w0 = m:SliderWidth(role, SIM_T)
  local h0 = m:CurrentHold(B)
  m:HandleInput(B, "Push", want, 0)
  local w1 = m:SliderWidth(role, SIM_T)
  local h1 = m:CurrentHold(B)
  m:HandleInput(B, "Push", -want, 0)
  local w2 = m:SliderWidth(role, SIM_T)
  print(string.format("role %s  width: none %.3f  right %.3f  wrong %.3f  hold: %s / %s", role, w0, w1, w2, tostring(h0), tostring(h1)))
  check(h0 == nil and h1 ~= nil, "pushing the right way = holding the move (" .. tostring(h1) .. ")")
  check(w1 > w0 * 1.15 and w2 < w0, "zone wider pushing right, narrower pushing wrong")
  m:HandleInput(B, "Push", want, 0)
  m:SliderRebuild(nil)
  local why = m.folder:GetAttribute(role == "o" and "SlWhyO" or "SlWhyD")
  check(why and why:find("PUSH"), "reason shown: " .. tostring(why))
  -- 3) stale input stops counting
  step(Config.Push.Stale + 0.2)
  if m.state == "Leg" then check(m:PushAlign(B, role) == 0, "stale push ignored") end
end
print("ERRORS", ERRORS)
