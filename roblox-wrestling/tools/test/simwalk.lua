-- Лобби: походка вне ковра. Тело идёт, бежит, разворачивается, прыгает и стоит.
-- Проверяем: ступня на опоре почти не скользит, ноги дотягиваются до цели (IK без «провисания»),
-- тело доворачивает плавно, нет NaN, части сустав-в-сустав совпадают с решателем поз,
-- дальние тела (LOD) обновляются реже.
local SRC = SRC_DIR
local RS = game:GetService("ReplicatedStorage")
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do makeModule(Server, n, SRC .. "/server/" .. n .. ".lua") end
loadAssets(Shared)
local Client = Instance.new("Folder"); Client.Name = "Client"
for _, n in ipairs({ "Visuals", "Referee" }) do makeModule(Client, n, SRC .. "/client/" .. n .. ".lua") end
local CS = game:GetService("CollectionService")
function CS:GetTagged(t) local r = {} for _, o in ipairs(workspace._c) do if o._attr["__tag_" .. t] then r[#r + 1] = o end end return r end
local cam = Instance.new("Camera"); cam._p.CFrame = CFrame.new(0, 20, 0); cam._p.ViewportSize = Vector2.new(1280, 720); cam._p.Name = "Camera"
workspace._p.CurrentCamera = cam
local Players = game:GetService("Players")
local plr = Instance.new("Player"); plr._p.UserId = 9
Players._p.LocalPlayer = plr
local CF = require(Server.CharacterFactory)
local Config = require(Shared.Config)
local Rig = require(Shared.Rig)
math.randomseed(SEED or 1)

ERRORS = 0
local function check(c, msg) if c then print("ok:", msg) else print("FAIL:", msg); ERRORS = ERRORS + 1 end end

local G = Config.Character.GroundOffset
-- сценарии: имя, функция(t) -> скорость, направление ходьбы (радианы)
-- ходят по большим кругам вокруг камеры (чтобы оставаться рядом); "far" — за пределом LodCull
local R = 30
local function circle(sp) return function(t) return sp, -sp * t / R end end
local plans = {
  { "walk", circle(6) },
  { "jog", circle(Config.Lobby.WalkSpeed) },
  { "run", circle(Config.Lobby.RunSpeed) },
  { "turns", function(t) return Config.Lobby.WalkSpeed, math.sin(t * 0.9) * 2.2 end },
  { "stop", function(t) return (t % 4 < 2) and Config.Lobby.WalkSpeed or 0, math.floor(t / 4) * 1.7 end },
  { "far", function(t) return Config.Lobby.WalkSpeed, 0 end },
}
local bodies = {}
for i, pl in ipairs(plans) do
  local m = CF.Make(pl[1]); m:SetAttribute("__tag_Body", true); m:SetAttribute("Skin", (i % 4) + 1)
  m.Parent = workspace
  local start = Vector3.new((i - 3) * 6 - R, G, 0)
  if pl[1] == "far" then start = Vector3.new(0, G, -300) end
  m.HumanoidRootPart.CFrame = CFrame.new(start)
  bodies[#bodies + 1] = { m = m, plan = pl[2], name = pl[1], pos = start, yaw = 0, vy = 0, h = 0 }
end
local Visuals = require(Client.Visuals)
local vis = Visuals.new()

local dt = 1 / 60
local stats = {}
local SNAP = SNAPFILE and {} or nil
local snapAt = { [150] = true, [163] = true, [176] = true, [600] = true }
for step = 1, math.floor((SIM_SECONDS or 20) / dt) do
  SIM_T = SIM_T + dt
  for _, b in ipairs(bodies) do
    local sp, dir = b.plan(SIM_T)
    -- корень Roblox поворачивается почти мгновенно (AutoRotate)
    b.yaw = dir
    local f = Vector3.new(-math.sin(dir), 0, -math.cos(dir))
    b.pos = b.pos + f * sp * dt
    -- прыжок у «jog» каждые 5 с
    if b.name == "jog" and SIM_T % 5 < dt and SIM_T > 1 then b.vy = Config.Lobby.JumpPower end
    if b.vy ~= 0 or b.h > 0 then
      b.h = b.h + b.vy * dt; b.vy = b.vy - 196.2 * dt
      if b.h <= 0 then b.h, b.vy = 0, 0 end
    end
    b.m.HumanoidRootPart.CFrame = CFrame.new(b.pos + Vector3.new(0, b.h, 0)) * CFrame.Angles(0, dir, 0)
  end
  vis:Update(dt)
  solveJoints()
  for _, b in ipairs(bodies) do
    local e = vis.ws[b.m]
    local s = stats[b.name] or { slip = 0, slipN = 0, reach = 0, joint = 0, turnMax = 0, posed = 0, air = 0 }
    stats[b.name] = s
    if e and not e.skip then
      s.posed = s.posed + 1
      local g = e.gait
      local P = e.anim.parts
      for _, side in ipairs({ "L", "R" }) do
        local a = P["Ankle" .. side]
        if a and g and g.air < 0.05 then
          local p = (g.ph + (side == "L" and 0 or 0.5)) % 1
          local planted = p < g.d * 0.9 and p > g.d * 0.1 and e.vel.Magnitude > 2
          local prev = b["last" .. side]
          if planted and prev then
            s.slip = s.slip + Vector3.new(a.X - prev.X, 0, a.Z - prev.Z).Magnitude / dt; s.slipN = s.slipN + 1
          end
          b["last" .. side] = planted and a or nil
          -- насколько IK не дотянулся до цели ступни
          local want = e.feetWorld and e.feetWorld[side]
          if want then s.reach = math.max(s.reach, (want - a).Magnitude) end
        end
      end
      if g then s.air = math.max(s.air, g.air) end
      s.turnMax = math.max(s.turnMax, math.abs(e.turnRate or 0))
      for internal, part in pairs(e.body.parts) do
        local want = P[internal]
        if want and type(want) == "table" and want.Position then
          local p = part._p.CFrame.Position
          if p.X ~= p.X then error("NaN " .. internal) end
          s.joint = math.max(s.joint, (p - want.Position).Magnitude)
        end
      end
    end
  end
  if SNAP and snapAt[step] then
    local out = {}
    for _, b in ipairs(bodies) do
      if b.name ~= "far" then
        for _, part in ipairs(vis.ws[b.m].list) do
          local t = part._p.Transparency or 0
          if t < 1 then
            local cf = part._p.CFrame; local mm = cf.m; local sz = part._p.Size; local c = part._p.Color
            local sh = tostring(part._p.Shape or "Block")
            sh = sh:find("Ball") and 0 or (sh:find("Cylinder") and 2 or 1)
            out[#out + 1] = string.format('{"p":[%.3f,%.3f,%.3f],"m":[%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f],"s":[%.3f,%.3f,%.3f],"c":"#%02x%02x%02x","sh":%d}',
              cf.p[1], cf.p[2], cf.p[3], mm[1], mm[2], mm[3], mm[4], mm[5], mm[6], mm[7], mm[8], mm[9], sz.X, sz.Y, sz.Z,
              math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255), sh)
          end
        end
      end
    end
    SNAP[#SNAP + 1] = string.format('{"label":"t=%.2f","parts":[%s]}', SIM_T, table.concat(out, ","))
  end
end
if SNAP then local f = io.open(SNAPFILE, "w"); f:write("[" .. table.concat(SNAP, ",") .. "]"); f:close() end

local frames = math.floor((SIM_SECONDS or 20) / dt)
for _, b in ipairs(plans) do
  local s = stats[b[1]]
  print(string.format("%-6s slip %.2f st/s  reach %.2f  joint %.1e  turn max %.1f rad/s  air %.2f  posed %d/%d",
    b[1], s.slipN > 0 and s.slip / s.slipN or 0, s.reach, s.joint, s.turnMax, s.air, s.posed, frames))
end
check(stats.walk.slip / math.max(1, stats.walk.slipN) < 1.0, "walk: planted foot barely slides")
check(stats.jog.slip / math.max(1, stats.jog.slipN) < 1.5, "jog: planted foot barely slides")
check(stats.run.slip / math.max(1, stats.run.slipN) < 5, "run: slide limited at full sprint")
check(stats.walk.reach < 0.15 and stats.jog.reach < 0.3, "legs reach their targets")
check(stats.turns.turnMax > 0.5 and stats.turns.turnMax < 20, "turning is smooth, not instant")
check(stats.jog.air > 0.5, "jump switches to air pose")
local worst = 0
for _, s in pairs(stats) do worst = math.max(worst, s.joint) end
check(worst < 1e-6, "Motor6D parts match the pose solver")
check(stats.far.posed < frames * 0.05, "far body (beyond LodCull) is not posed every frame")
check(stats.walk.posed == frames, "near body posed every frame")
