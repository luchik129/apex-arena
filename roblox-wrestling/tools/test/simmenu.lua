local SRC = SRC_DIR
local RS = game:GetService("ReplicatedStorage")
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do makeModule(Server, n, SRC .. "/server/" .. n .. ".lua") end
loadAssets(Shared)
local Client = Instance.new("Folder"); Client.Name = "Client"
for _, n in ipairs({ "HUD", "Input", "Visuals", "Controller", "CameraRig", "Referee", "Menu", "LocationFX" }) do makeModule(Client, n, SRC .. "/client/" .. n .. ".lua") end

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

local HUD = require(Client.HUD); local Input = require(Client.Input)
local Visuals = require(Client.Visuals); local Controller = require(Client.Controller); local CameraRig = require(Client.CameraRig)
local hud = HUD.new(); local input = Input.new(hud); local vis = Visuals.new()
local ctl = Controller.new(vis, input); local camr = CameraRig.new(vis, input)
ctl:SetCharacter(pm)
local folder = RS:WaitForChild("Matches"):WaitForChild("Mat1")
hud:BindMatch(folder, "B")
local HS = game:GetService("HttpService")
function HS:JSONDecode(s)
  -- tiny decoder good enough for our payloads
  local f = load("return " .. s:gsub('%[', '{'):gsub('%]', '}'):gsub('"([%w_]+)":', '["%1"]='))
  return f()
end
function Players:GetUserThumbnailAsync() return "rbxthumb://x", true end
local Menu = require(Client.Menu); local LocationFX = require(Client.LocationFX)
local Locations = require(Shared.Locations)
local hud = HUD.new()
local input = Input.new(hud)
local menu = Menu.new(hud)
local entered = {}
local locfx = LocationFX.new(function(def) entered[#entered + 1] = def.id end)
plr:SetAttribute("Rating", 1234); plr:SetAttribute("Tier", "CONFERENCE"); plr:SetAttribute("Wins", 5); plr:SetAttribute("Losses", 2)
plr:SetAttribute("Ranked", 4); plr:SetAttribute("Mode", "lobby")
local RS2 = game:GetService("ReplicatedStorage")
local lb = Instance.new("Folder"); lb.Name = "Leaderboards"; lb.Parent = RS2
lb:SetAttribute("rating", '[{"id":1,"name":"Alice","value":1500},{"id":2,"name":"Bob","value":1100}]')
lb:SetAttribute("server", '[{"id":9,"name":"Me","rating":1234,"wins":5,"losses":2,"pins":1,"tier":"CONFERENCE"}]')
RS2:SetAttribute("LiveMatches", '[{"id":3,"loc":"HIGH SCHOOL GYM","a":"Alice","b":"Bob","sa":2,"sb":0,"mode":"ranked"}]')
local evs = {
  { type = "OpenMenu" }, { type = "State", state = "lobby" }, { type = "Toast", text = "hello" },
  { type = "Queue", on = true, t0 = 0 }, { type = "Queue", on = true, long = true, t0 = 0 }, { type = "Queue", on = false },
  { type = "PickBot" }, { type = "Challenge", from = 5, name = "Bob", rating = 1100 },
  { type = "State", state = "match" },
  { type = "Result", win = true, how = "FALL", mode = "ranked", ranked = true, delta = 21, rating = 1255, oldRating = 1234, tier = "CONFERENCE",
    promoted = false, demoted = false, score = { me = 8, him = 2 }, opp = "Bob", stats = { TD = 2, E = 1, R = 0, NF = 1 }, streak = 3, time = 12, canRematch = true },
  { type = "RematchAsk", name = "Bob" }, { type = "OppLeft", name = "Bob" }, { type = "Rematch" },
  { type = "Result", win = false, how = "DECISION", mode = "bot", ranked = false, delta = 0, rating = 1255, oldRating = 1255, tier = "CONFERENCE",
    promoted = false, demoted = false, score = { me = 1, him = 4 }, opp = "Sparring Bot", stats = { TD = 0, E = 1, R = 0, NF = 0 }, streak = 0, time = 12, canRematch = true },
  { type = "State", state = "spectate" }, { type = "State", state = "lobby" },
}
local dt = 1 / 30
for i, ev in ipairs(evs) do
  menu:OnLobbyEvent(ev)
  for _ = 1, 15 do SIM_T = SIM_T + dt; runTasks(); menu:Update(dt); locfx:Update(dt) end
end
menu:OnMatchEvent({ type = "Intro", a = pm, b = bm, dur = 3, mode = "ranked", loc = "state", t0 = SIM_T })
for _ = 1, 120 do SIM_T = SIM_T + dt; runTasks(); menu:Update(dt) end
-- open boards/live modals via their methods if present
for _, k in ipairs({ "OpenBoards", "OpenLive", "ShowPlace" }) do
  if menu[k] then local ok, e = pcall(menu[k], menu, Locations.ById.state); print(k, ok, e or "") end
end
-- move camera across locations
for _, def in ipairs(Locations.List) do
  cam._p.CFrame = CFrame.new(def.origin.X, 8, def.origin.Z)
  for _ = 1, 20 do SIM_T = SIM_T + dt; locfx:Update(dt) end
end
local SENT = {}
function MockInst.FireServer(self, ...) SENT[#SENT + 1] = table.concat({ tostring(select(1, ...)), tostring(select(2, ...) or ""), tostring(select(3, ...) or "") }, " ") end
menu:OnLobbyEvent({ type = "State", state = "lobby" }); menu:OnLobbyEvent({ type = "OpenMenu" })
local n = 0
for pass = 1, 2 do
  for _, b in ipairs(pg:GetDescendants()) do
    if b._p.ClassName == "TextButton" or b._p.ClassName == "ImageButton" then
      n = n + 1
      local ok, e = pcall(function() b.Activated:Fire() end)
      if not ok then print("BTN ERR", b.Name, b.Text, e); ERRORS = ERRORS + 1 end
      for _ = 1, 3 do SIM_T = SIM_T + dt; runTasks(); menu:Update(dt) end
    end
  end
end
print("buttons fired", n)
local cnt = {} for _, x in ipairs(SENT) do cnt[x] = (cnt[x] or 0) + 1 end
for k, v in pairs(cnt) do print("sent", k, v) end
print("entered", table.concat(entered, ","))
print("ERRORS", ERRORS)
