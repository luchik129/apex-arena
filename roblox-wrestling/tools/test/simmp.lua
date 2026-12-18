local SRC = SRC_DIR
local RS = game:GetService("ReplicatedStorage")
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do makeModule(Server, n, SRC .. "/server/" .. n .. ".lua") end
loadAssets(Shared)
SERVER = Server
math.randomseed(SEED or 3)
local Config = require(Shared.Config)
Config.Rules.PeriodLength = PERIOD or 20
local Game = require(Server.Game)
local Players = game:GetService("Players")
local DSS = game:GetService("DataStoreService")
-- returning players (done tutorial)
DSS:GetDataStore("FolkstyleProfiles_v1"):SetAsync("u_101", { tutDone = true, rating = 1040, wins = 3, losses = 1 })
DSS:GetDataStore("FolkstyleProfiles_v1"):SetAsync("u_102", { tutDone = true, rating = 980, ranked = 12 })

task.spawn(Game.Start)
local Lobby = RS.Remotes.Lobby
local Input = RS.Remotes.Input
local dt = 1 / 30
local function step(sec, f)
  for _ = 1, math.floor(sec / dt + 0.5) do
    SIM_T = SIM_T + dt
    runTasks()
    Game.Update(dt)
    physicsStep(dt)
    if f then f() end
  end
end
local seen = 0
local function events(filter)
  local out = {}
  for i = seen + 1, #LOG do local e = LOG[i]; if e._to and (not filter or filter(e)) then out[#out + 1] = e end end
  return out
end
local function flushPrint(tag)
  for i = seen + 1, #LOG do
    local e = LOG[i]
    if e._to and e.type ~= "Reject" then
      local extra = ""
      if e.type == "Result" then extra = string.format(" win=%s how=%s mode=%s delta=%s rating=%s->%s tier=%s score=%d-%d promo=%s", tostring(e.win), e.how, e.mode, tostring(e.delta), e.oldRating, e.rating, e.tier, e.score.me, e.score.him, tostring(e.promoted))
      elseif e.text then extra = " " .. e.text
      elseif e.state then extra = " " .. e.state
      elseif e.on ~= nil then extra = " on=" .. tostring(e.on) .. (e.long and " long" or "") end
      print(string.format("%7.1f [%s] -> %-7s %s%s", SIM_T, tag or "", e._to.Name, e.type, extra))
    end
  end
  seen = #LOG
end
local function st(p) local s = Game.ps[p]; return s and s.state or "nil" end
local function check(cond, msg) if not cond then ERRORS = ERRORS + 1; print("CHECK FAILED:", msg) else print("ok:", msg) end end

local slots = { "S", "A", "H" }
local held = {}
local function fight(...)
  local ps = { ... }
  return function()
    for _, p in ipairs(ps) do
      if math.random() < 0.08 then
        held[p] = held[p] or {}
        local s = slots[math.random(3)]
        if held[p][s] then Input.OnServerEvent:Fire(p, "R", s, SIM_T); held[p][s] = nil
        else Input.OnServerEvent:Fire(p, "P", s, SIM_T - 0.05); held[p][s] = true end
      end
      local gs = Game.ps[p]
      if gs and gs.m and gs.m.state == "Choice" and gs.m.chooser == gs.w then Input.OnServerEvent:Fire(p, "Choose", "Neutral") end
    end
  end
end

-- join
local p1 = makePlayer(101, "Alice")
local p2 = makePlayer(102, "Bob")
task.spawn(function() Players.PlayerAdded:Fire(p1) end)
task.spawn(function() Players.PlayerAdded:Fire(p2) end)
step(2); flushPrint("join")
check(st(p1) == "lobby" and st(p2) == "lobby", "both in lobby")
check(p1:GetAttribute("Rating") == 1040, "rating loaded from store " .. tostring(p1:GetAttribute("Rating")))
check(p1.Character and p1.Character:GetAttribute("Skin") ~= nil, "character spawned")

-- lobby pad touch (HumanoidRootPart enters the ranked pad)
local padT = workspace.World.Lobby.Pads.Pad_ranked.PadTouch
padT.Touched:Fire(p1.Character.HumanoidRootPart)
step(0.3)
check(st(p1) == "queue", "pad touch -> queue")
Lobby.OnServerEvent:Fire(p1, "Cancel")
step(0.3)
check(st(p1) == "lobby", "cancel -> lobby")
local row1 = workspace.World.Lobby.Boards.Board_server.Panel.Screen.List.Row1.Text
check(row1 and row1:find("Alice") or row1:find("Bob"), "server board row1: " .. tostring(row1))
local spawnY = p1.Character.HumanoidRootPart.Position.Y
check(math.abs(spawnY - 3.5) < 0.6, "spawned at lobby spawn height " .. spawnY)
check(p1.Character.Head.NameTag.N.Text == "Alice" and p1.Character.Head.NameTag.Enabled, "name tag filled")
check(p1.Character.HumanoidRootPart.ChallengePrompt.Enabled and p1.Character.HumanoidRootPart.ChallengePrompt.ObjectText == "Alice", "challenge prompt enabled")
step(3.5) -- pad debounce
-- ranked queue via remote
Lobby.OnServerEvent:Fire(p1, "Queue", "ranked")
step(0.5)
check(st(p1) == "queue", "p1 queued")
Lobby.OnServerEvent:Fire(p2, "Queue", "ranked")
step(1.5); flushPrint("queue")
check(st(p1) == "match" and st(p2) == "match", "ranked match started")
local s1 = Game.ps[p1]
check(s1.m and s1.m.mode == "ranked", "mode ranked loc=" .. tostring(s1.m and s1.m.loc))
local m = s1.m
-- intro then neutral
step(4); flushPrint("intro")
check(m.state ~= "Stopped" and m.state ~= "Over", "match running after intro: " .. tostring(m.state))
-- fight until over
local t0 = SIM_T
local f = fight(p1, p2)
while m.state ~= "Over" and SIM_T - t0 < 400 do step(1, f) end
flushPrint("match1")
check(m.state == "Over", "ranked match ended: " .. tostring(m.result) .. " " .. m.score.A .. "-" .. m.score.B)
step(0.5); flushPrint("res")
-- rematch
Lobby.OnServerEvent:Fire(p1, "Rematch")
step(0.2)
Lobby.OnServerEvent:Fire(p2, "Rematch")
step(0.5); flushPrint("rematch")
check(m.state ~= "Over" and st(p1) == "match", "rematch started state=" .. tostring(m.state))
step(5, f)
-- p2 leaves mid-match -> forfeit
Lobby.OnServerEvent:Fire(p2, "Leave")
step(0.5); flushPrint("leave")
check(st(p2) == "lobby", "p2 back in lobby")
check(m.result == "FORFEIT", "forfeit recorded: " .. tostring(m.result))
step(13); flushPrint("after")
check(st(p1) == "lobby", "p1 back in lobby after result timeout: " .. st(p1))
check(m.slots.A == nil and m.slots.B == nil, "mat cleared")

-- bot match
Lobby.OnServerEvent:Fire(p1, "Queue", "bot", 3)
step(0.5); flushPrint("bot")
local mb = Game.ps[p1].m
check(mb and mb.mode == "bot" and mb:BotWrestler() ~= nil and mb.botLevel == 3, "bot match lvl3 loc=" .. tostring(mb and mb.loc))
t0 = SIM_T
local fb = fight(p1)
while mb.state ~= "Over" and SIM_T - t0 < 400 do step(1, fb) end
step(0.5); flushPrint("botend")
check(mb.state == "Over", "bot match ended " .. tostring(mb.result))
Lobby.OnServerEvent:Fire(p1, "Lobby")
step(0.5); flushPrint("botlobby")
check(st(p1) == "lobby" and mb.slots.A == nil and mb.slots.B == nil, "bot match cleared after Lobby")
local botsLeft = 0
for _, c in ipairs(workspace:GetChildren()) do if c.Name == "SparringBot" then botsLeft = botsLeft + 1 end end
check(botsLeft == 0, "no stray bots: " .. botsLeft)

-- new player -> auto tutorial -> skip
local p3 = makePlayer(103, "Cara")
task.spawn(function() Players.PlayerAdded:Fire(p3) end)
step(2.5); flushPrint("p3")
check(st(p3) == "match" and Game.ps[p3].m.mode == "tutorial", "new player auto-tutorial")
Input.OnServerEvent:Fire(p3, "Tut", "skip")
step(1); flushPrint("skip")
check(st(p3) == "lobby", "tutorial skip -> lobby")
check(p3:GetAttribute("TutDone") == true, "tutDone set")

-- challenge
Lobby.OnServerEvent:Fire(p1, "Challenge", 102)
step(0.3); flushPrint("chal")
Lobby.OnServerEvent:Fire(p2, "Answer", 101, true)
step(0.5); flushPrint("ans")
local mf = Game.ps[p1].m
check(mf and mf.mode == "friendly" and Game.ps[p2].m == mf, "friendly match")
step(4)
Game.RefreshLive()
local live = RS:GetAttribute("LiveMatches")
print("live:", live)
check(live and live:find("Alice"), "live list has match")
Lobby.OnServerEvent:Fire(p3, "Watch", mf.id)
step(0.3); flushPrint("watch")
check(st(p3) == "spectate", "p3 spectating")
local r2 = p2:GetAttribute("Rating")
removePlayer(p1)
step(0.5); flushPrint("disc")
check(p2:GetAttribute("Rating") == r2, "friendly forfeit no rating change")
step(13); flushPrint("disc2")
check(st(p2) == "lobby", "p2 lobby after friendly")
Lobby.OnServerEvent:Fire(p3, "Leave")
step(0.2)
check(st(p3) == "lobby", "spectator leave")

-- leaderboards flush/read
step(130)
flushPrint("lb")
for n, s in pairs(DS_OSTORES) do local c = 0 for k, v in pairs(s) do c = c + 1 end print("ordered", n, c) end
print("RS rating board:", RS:GetAttribute("rating"), RS.Leaderboards and RS.Leaderboards:GetAttribute("rating"))
print("server board:", RS.Leaderboards and RS.Leaderboards:GetAttribute("server"))
local saved = DS_STORES["FolkstyleProfiles_v1"].data["u_101"]
check(saved and saved._lock == nil, "p1 profile saved and released, rating=" .. tostring(saved and saved.rating) .. " wins=" .. tostring(saved and saved.wins))
RUN_CLOSE(); step(1)
print("ERRORS", ERRORS)
