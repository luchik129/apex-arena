local SRC = SRC_DIR
local RS = game:GetService("ReplicatedStorage")
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do makeModule(Server, n, SRC .. "/server/" .. n .. ".lua") end
loadAssets(Shared)
local Client = Instance.new("Folder"); Client.Name = "Client"
for _, n in ipairs({ "HUD", "Input", "Visuals", "Controller", "CameraRig", "Referee" }) do makeModule(Client, n, SRC .. "/client/" .. n .. ".lua") end

local CS = game:GetService("CollectionService")
function CS:GetTagged(t) local r = {} for _, o in ipairs(workspace._c) do if o._attr["__tag_" .. t] then r[#r + 1] = o end end return r end
local UIS = game:GetService("UserInputService"); UIS._p.TouchEnabled = false; UIS._p.KeyboardEnabled = true
local cam = Instance.new("Camera"); cam._p.CFrame = CFrame.new(0, 10, 10); cam._p.ViewportSize = Vector2.new(1280, 720); cam._p.Name = "Camera"
workspace._p.CurrentCamera = cam

local Match = require(Server.Match); local CF = require(Server.CharacterFactory)
math.randomseed(SEED or 1)
local m = Match.new(1, CFrame.new(0, 0.4, 0))
local bm = CF.Make("Bot"); bm.Parent = workspace; local A = m:AddWrestler(bm, nil, true)
local pm = CF.Make("Me"); pm.Parent = workspace
local Players = game:GetService("Players")
local plr = Instance.new("Player"); plr._p.DisplayName = "Me"; plr._p.UserId = 9; plr._p.Character = pm
local pg = Instance.new("PlayerGui"); pg.Name = "PlayerGui"; pg.Parent = plr
Players._p.LocalPlayer = plr
local B = m:AddWrestler(pm, plr, false)
m.botLevel = LEVEL or 2

local PENDING = {}
function MockInst.FireServer(self, a, s, t) table.insert(PENDING, { a, s, t }) end

if SLOTTEST then
  local A = game:GetService("ReplicatedStorage").Animations
  A.Stance.AnimationId = "rbxassetid://111"; A.Stance:SetAttribute("Loop", true)
  A.DoubleLeg.AnimationId = "rbxassetid://222"
end
local HUD = require(Client.HUD); local Input = require(Client.Input)
local Visuals = require(Client.Visuals); local Controller = require(Client.Controller); local CameraRig = require(Client.CameraRig)
local hud = HUD.new(); local input = Input.new(hud); local vis = Visuals.new()
local ctl = Controller.new(vis, input); local camr = CameraRig.new(vis, input)
ctl:SetCharacter(pm)
local folder = RS:WaitForChild("Matches"):WaitForChild("Mat1")
hud:BindMatch(folder, "B")
hud:SetVisuals(vis)
input:OnSlot(function(sl, d) hud:SetHeld(sl, d); ctl:Slot(sl, d) end)
local SLOTS = { "S", "A", "H" }
local heldUntil = {}

local dt = 1 / 60
SNAPPED = {}
if SNAPAUTO then SNAPOUT = {}; SNAPFILE = SNAPFILE or "snapshots.json" end
if SNAPAUTO and FIRST then camr:ToggleMode() end
local acts = { "Hand", "SingleLeg", "DoubleLeg", "HighCrotch", "Sprawl", "Downblock" }
local logi = 1
local maxErr = 0
for step = 1, math.floor((SIM_SECONDS or 60) / dt) do
  SIM_T = SIM_T + dt
  if step % 90 == 0 then
    input.held = {}
    local keys = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D }
    input.held[keys[math.random(4)]] = true
  end
  if math.random() < (ACTP or 0.03) then
    local sl = SLOTS[math.random(#SLOTS)]
    if not heldUntil[sl] then input:Fire(sl, true); heldUntil[sl] = SIM_T + (math.random() < 0.5 and 0.05 or math.random() * 1.5) end
  end
  for sl, u in pairs(heldUntil) do if SIM_T >= u then input:Fire(sl, false); heldUntil[sl] = nil end end
  if step == 600 then camr:ToggleMode() end
  if step == 1200 then camr:ToggleMode() end
  for _, p in ipairs(PENDING) do m:HandleInput(B, p[1], p[2], p[3]) end
  PENDING = {}
  m:Update(dt)
  physicsStep(dt)
  while logi <= #LOG do
    local ev = LOG[logi]; logi = logi + 1
    if ev._to == nil or ev._to == plr then
      vis:OnEvent(ev); ctl:OnEvent(ev); camr:OnEvent(ev); hud:OnEvent(ev)
      if SNAPAUTO and ev.type == "Pos" and ev.state ~= "Trans" and not SNAPPED[ev.state .. camr.mode] then
        SNAPPED[ev.state .. camr.mode] = true; SNAPS = SNAPS or {}; SNAPS[step + 45] = true
      end
    end
  end
  ctl:Update(dt); hud:Update(dt); vis:Update(dt); camr:Update(dt)
  solveJoints()
  -- rendered (joint-solved) part positions must match the pose solver
  for model, e in pairs(vis.ws) do
    local slotOn = vis:SlotAnim(e)
    if slotOn then SLOTFRAMES = (SLOTFRAMES or 0) + 1 end
    if not slotOn then
      for internal, part in pairs(e.body.parts) do
        local want = e.anim.parts[internal]
        if want and type(want) == "table" and want.Position then
          local d = (part._p.CFrame.Position - want.Position).Magnitude
          JOINTERR = math.max(JOINTERR or 0, d)
        end
      end
    end
  end
  for _, r in pairs(vis.referee.refs) do
    for internal, part in pairs(r.body.parts) do
      local want = r.anim.parts[internal]
      if want and want.Position then REFERR = math.max(REFERR or 0, (part._p.CFrame.Position - want.Position).Magnitude) end
    end
  end
  for _, r in pairs(vis.referee.refs) do
    if r.pos then
      if REFLAST then REFPATH = (REFPATH or 0) + (r.pos - REFLAST).Magnitude end
      REFLAST = r.pos
      if r.goal and (not REFGOAL or (r.goal - REFGOAL).Magnitude > 0.5) then REFGOALS = (REFGOALS or 0) + 1; REFGOAL = r.goal; local st = vis.vs[r.id] and vis.vs[r.id].state or "?"; REFBY = REFBY or {}; REFBY[st .. "/" .. tostring(r.goalPosture)] = (REFBY[st .. "/" .. tostring(r.goalPosture)] or 0) + 1 end
    end
  end
  if FPSTEP and step % 300 == 0 then camr:ToggleMode() end
  if SNAPS and SNAPS[step] then
    local myP = vis:PartCF(pm, "Pelvis").Position; local opP = vis:PartCF(bm, "Pelvis").Position; local myH = vis:PartCF(pm, "Head")
    print("snap", step, "me", tostring(myP), "opp", tostring(opP), "cam", tostring(cam._p.CFrame.Position), "camLook", tostring(cam._p.CFrame.LookVector), "myHeadLook", tostring(myH.LookVector))
    local out = {}
    local lists = {}
    for _, e in pairs(vis.ws) do lists[#lists+1] = e.list end
    for _, r in pairs(vis.referee.refs) do lists[#lists+1] = r.list end
    for _, lst in ipairs(lists) do
      for _, part in ipairs(lst) do
        if (part._p.LocalTransparencyModifier or 0) >= 1 or (part._p.Transparency or 0) >= 1 then goto skip end
        do
        local cf = part._p.CFrame; local mm = cf.m; local sz = part._p.Size; local c = part._p.Color
        local sh = tostring(part._p.Shape or "Block"); sh = sh:find("Ball") and 0 or (sh:find("Cylinder") and 2 or 1)
        out[#out+1] = string.format('{"p":[%.3f,%.3f,%.3f],"m":[%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f],"s":[%.3f,%.3f,%.3f],"c":"#%02x%02x%02x","sh":%d}', cf.p[1],cf.p[2],cf.p[3], mm[1],mm[2],mm[3],mm[4],mm[5],mm[6],mm[7],mm[8],mm[9], sz.X,sz.Y,sz.Z, math.floor(c.R*255),math.floor(c.G*255),math.floor(c.B*255), sh)
        end
        ::skip::
      end
    end
    local cc = cam._p.CFrame; local cm = cc.m
    local tn = (vis:StateOf(pm)) .. "/" .. (vis:TrackName(pm) or "-")
    SNAPOUT[#SNAPOUT+1] = string.format('{"label":"t=%.1f me:%s %s","cam":{"p":[%.3f,%.3f,%.3f],"m":[%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f],"fov":%.1f},"parts":[%s]}', SIM_T, tostring(tn), camr.mode, cc.p[1],cc.p[2],cc.p[3], cm[1],cm[2],cm[3],cm[4],cm[5],cm[6],cm[7],cm[8],cm[9], cam._p.FieldOfView, table.concat(out, ","))
  end
  if CAMCHECK and step % 120 == 0 and not vis:TrackName(pm) then
    local myP = vis:PartCF(pm, "Pelvis").Position; local opP = vis:PartCF(bm, "Pelvis").Position
    local camP = cam._p.CFrame.Position; local look = cam._p.CFrame.LookVector
    local toOpp = (opP - myP); local camToMe = (myP - camP)
    print(string.format("t=%.1f camDist=%.1f camH=%.1f look.toOpp=%.2f look.toMe=%.2f sep=%.1f", SIM_T, camToMe.Magnitude, camP.Y, look:Dot(toOpp.Unit), look:Dot(camToMe.Unit), Vector3.new(toOpp.X,0,toOpp.Z).Magnitude))
  end
  -- sanity: NaN check on parts
  for _, e in pairs(vis.ws) do
    for _, part in ipairs(e.list) do
      local p = part._p.CFrame.Position
      if p.X ~= p.X or p.Y ~= p.Y then error("NaN part " .. part._p.Name .. " step " .. step) end
      if p.Y < -0.5 then maxErr = math.max(maxErr, -p.Y) end
    end
  end
end
if SNAPOUT then local f = io.open(SNAPFILE, "w"); f:write("[" .. table.concat(SNAPOUT, ",") .. "]"); f:close() end
print("slot frames", SLOTFRAMES, "loaded anims", LOADED_ANIMS)
print("joint-solved vs pose max err", JOINTERR, "referee", REFERR)
print("ok frames", math.floor((SIM_SECONDS or 60) / dt), "bulk parts moved", BULK, "score", m.score.A, m.score.B, "below-floor max", maxErr)
print("cam", tostring(cam._p.CFrame.Position), "fov", cam._p.FieldOfView, "type", tostring(cam._p.CameraType))
local seen = {}
for _, ev in ipairs(LOG) do if ev.type == "Pos" then seen[ev.state] = (seen[ev.state] or 0) + 1 end end
local parts = {}
for k, v in pairs(seen) do parts[#parts+1] = k .. "=" .. v end
print("states", table.concat(parts, " "))
print("situation", hud.situation.Text, "| prompt", hud.prompt.Text, "| goals", hud.goalL.Text, hud.goalR.Text)
local refN = 0 for _ in pairs(vis.refs or {}) do refN = refN + 1 end
print("refs", refN, vis.referee and "ref obj" or "")

print("ref path", REFPATH, "goal changes", REFGOALS, "per min", (REFGOALS or 0) / ((SIM_SECONDS or 60) / 60))

for k, v in pairs(REFBY or {}) do print("  ", k, v) end
