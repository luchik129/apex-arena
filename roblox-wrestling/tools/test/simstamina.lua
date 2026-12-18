-- Замер выносливости: игрок «жмёт всё подряд» MASH_SECONDS, потом отдыхает (стоит в стойке).
local SRC = SRC_DIR
local RS = game:GetService("ReplicatedStorage")
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do makeModule(Server, n, SRC .. "/server/" .. n .. ".lua") end
loadAssets(Shared)
local Match = require(Server.Match); local CF = require(Server.CharacterFactory); local Config = require(Shared.Config)
math.randomseed(SEED or 4)
local m = Match.new(1, CFrame.new(0, 0.4, 0))
local bm = CF.Make("Bot"); bm.Parent = workspace; local A = m:AddWrestler(bm, nil, true)
local pm = CF.Make("P"); pm.Parent = workspace
local B = m:AddWrestler(pm, { DisplayName = "P", UserId = 7 }, false)
m.botLevel = 2
local dt = 1 / 60
local slots = { "S", "A", "H" }
local held = {}
local MASH = MASH_SECONDS or 40
local first0, gassedT, samples, minS = nil, 0, {}, 100
local recStart, rec80
for step = 1, math.floor((MASH + 40) / dt) do
  SIM_T = SIM_T + dt
  local mashing = SIM_T < MASH
  if mashing and math.random() < (PRESS_RATE or 8) * dt then
    local s = slots[math.random(3)]
    if held[s] then m:HandleInput(B, "R", s, SIM_T); held[s] = nil
    else m:HandleInput(B, "P", s, SIM_T); held[s] = true end
  end
  if not mashing then for s in pairs(held) do m:HandleInput(B, "R", s, SIM_T); held[s] = nil end end
  if mashing and not B.root._p.Anchored then
    local d = (A.root.Position - B.root.Position); d = Vector3.new(d.X, 0, d.Z)
    if d.Magnitude > 4 then B.hum:Move(d.Unit); B.hum.WalkSpeed = 6 else B.hum:Move(Vector3.zero) end
  end
  m:Update(dt); physicsStep(dt)
  local s = B.stamina
  if mashing then
    if s < Config.Stamina.Gassed then gassedT = gassedT + dt; first0 = first0 or SIM_T end
    minS = math.min(minS, s)
  else
    recStart = recStart or { t = SIM_T, s = s }
    if not rec80 and s >= 80 then rec80 = SIM_T - recStart.t end
  end
  if step % 60 == 0 then samples[#samples + 1] = string.format("%.0f", s) end
end
print("stamina/s:", table.concat(samples, " "))
print(string.format("STAMINA first gassed at %.1fs | gassed %.0f%% of mash | min %.0f | after mash %.0f -> 80 in %s s | score %s-%s",
  first0 or -1, 100 * gassedT / MASH, minS, recStart and recStart.s or -1, rec80 and string.format("%.1f", rec80) or "never", m.score.A, m.score.B))
