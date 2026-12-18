-- ВЕБ-ЭМУЛЯТОР: тот же код игры (сервер матча, бот, позы, камера, интерфейс) в браузере.
-- Работает поверх офлайн-моков tools/lua (как тесты), а картинку рисует tools/emu/index.html.
-- Это инструмент проверки, не игра: физика упрощена (ровный пол), звуков и сети нет.
local Inst = MockInst
local RS = game:GetService("ReplicatedStorage")

---------------------------------------------------------------------------------------------
-- Доработки моков для живого запуска
---------------------------------------------------------------------------------------------
-- UDim2 с настоящей арифметикой (интерфейсу нужны размеры)
do
  local U2 = {}
  U2.__index = U2
  local function mk(sx, ox, sy, oy) return setmetatable({ X = { Scale = sx or 0, Offset = ox or 0 }, Y = { Scale = sy or 0, Offset = oy or 0 } }, U2) end
  U2.__add = function(a, b) return mk(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset) end
  U2.__sub = function(a, b) return mk(a.X.Scale - b.X.Scale, a.X.Offset - b.X.Offset, a.Y.Scale - b.Y.Scale, a.Y.Offset - b.Y.Offset) end
  function U2:Lerp(b, t)
    return mk(self.X.Scale + (b.X.Scale - self.X.Scale) * t, self.X.Offset + (b.X.Offset - self.X.Offset) * t,
      self.Y.Scale + (b.Y.Scale - self.Y.Scale) * t, self.Y.Offset + (b.Y.Offset - self.Y.Offset) * t)
  end
  UDim2.new = mk
  UDim2.fromOffset = function(x, y) return mk(0, x, 0, y) end
  UDim2.fromScale = function(x, y) return mk(x, 0, y, 0) end
end

-- твины: сразу ставим конечные значения (анимации интерфейса в эмуляторе мгновенные)
function Inst:Create(obj, info, props)
  local done = Signal and Signal.new and Signal.new() or nil
  return {
    Play = function() for k, v in pairs(props) do obj[k] = v end end,
    Cancel = function() end,
    Pause = function() end,
    Completed = setmetatable({}, { __index = function() return function() return {} end end }),
  }
end

-- task.delay / task.defer по игровому времени
local queue = {}
task.delay = function(t, f, ...) queue[#queue + 1] = { at = SIM_T + (t or 0), f = f, args = table.pack(...) } end
task.defer = function(f, ...) queue[#queue + 1] = { at = SIM_T, f = f, args = table.pack(...) } end
local function runQueue()
  local i = 1
  while i <= #queue do
    local q = queue[i]
    if q.at <= SIM_T then
      table.remove(queue, i)
      local ok, e = pcall(q.f, table.unpack(q.args, 1, q.args.n))
      if not ok then print("delay error: " .. tostring(e)) end
    else
      i = i + 1
    end
  end
end

---------------------------------------------------------------------------------------------
-- Загрузка кода игры
---------------------------------------------------------------------------------------------
local SRC = SRC_DIR
local Shared = Instance.new("Folder"); Shared.Name = "Shared"; Shared.Parent = RS
for _, n in ipairs(SHARED_LIST) do makeModule(Shared, n, SRC .. "/shared/" .. n .. ".lua") end
local Server = Instance.new("Folder"); Server.Name = "Server"
for _, n in ipairs(SERVER_LIST) do makeModule(Server, n, SRC .. "/server/" .. n .. ".lua") end
loadAssets(Shared)
local Client = Instance.new("Folder"); Client.Name = "Client"
for _, n in ipairs({ "HUD", "Input", "Visuals", "Controller", "CameraRig", "Referee" }) do makeModule(Client, n, SRC .. "/client/" .. n .. ".lua") end

local CS = game:GetService("CollectionService")
function CS:GetTagged(t) local r = {} for _, o in ipairs(workspace._c) do if o._attr["__tag_" .. t] then r[#r + 1] = o end end return r end
local UIS = game:GetService("UserInputService")
UIS._p.TouchEnabled = TOUCH and true or false
UIS._p.KeyboardEnabled = not TOUCH
local cam = Instance.new("Camera"); cam._p.CFrame = CFrame.new(0, 10, 10); cam._p.ViewportSize = Vector2.new(VIEW_W or 1280, VIEW_H or 720)
cam._p.Name = "Camera"; cam._p.FieldOfView = 70
workspace._p.CurrentCamera = cam

local Config = require(Shared.Config)
local Match = require(Server.Match)
local CF = require(Server.CharacterFactory)
local Players = game:GetService("Players")
local plr = Instance.new("Player"); plr._p.DisplayName = "You"; plr._p.Name = "You"; plr._p.UserId = 7
local pg = Instance.new("PlayerGui"); pg.Name = "PlayerGui"; pg.Parent = plr
Players._p.LocalPlayer = plr

local HUD = require(Client.HUD); local Input = require(Client.Input)
local Visuals = require(Client.Visuals); local Controller = require(Client.Controller); local CameraRig = require(Client.CameraRig)

local E = { mode = nil }
EMU = E
local G = Config.Character.GroundOffset

local function clearWorld()
  for _, c in ipairs(workspace:GetChildren()) do
    if c._p.ClassName == "Model" and c:FindFirstChild("Humanoid") then c.Parent = nil end
  end
  local mf = RS:FindFirstChild("Matches")
  if mf then mf.Parent = nil end
  for _, c in ipairs(pg:GetChildren()) do c.Parent = nil end
  LOG = {}
  queue = {}
end

-- центр ковра 1 в зале Gym
local function matCF(loc)
  local f = workspace.World:FindFirstChild(loc)
  local mats = f and f:FindFirstChild("Mats")
  local m1 = mats and mats:FindFirstChild("Mat1")
  local base = m1 and m1:FindFirstChild("Base")
  return base._p.CFrame * CFrame.new(0, base._p.Size.Y / 2, 0)
end

local PENDING = {}
function MockInst.FireServer(self, a, s, t) PENDING[#PENDING + 1] = { a, s, t } end

local function startClient(char)
  local hud = HUD.new(); local input = Input.new(hud); local vis = Visuals.new()
  local ctl = Controller.new(vis, input); local camr = CameraRig.new(vis, input)
  ctl:SetCharacter(char)
  input:OnSlot(function(sl, d) hud:SetHeld(sl, d); ctl:Slot(sl, d) end)
  hud:SetVisuals(vis, ctl)
  E.hud, E.input, E.vis, E.ctl, E.camr = hud, input, vis, ctl, camr
end

function E.StartMatch(level)
  clearWorld()
  E.mode = "match"
  local m = Match.new(1, matCF("Gym"))
  local bm = CF.Make("Bot"); bm.Parent = workspace
  local A = m:AddWrestler(bm, nil, true)
  local pm = CF.Make("You"); pm.Parent = workspace
  plr._p.Character = pm
  local B = m:AddWrestler(pm, plr, false)
  m.botLevel = level or 2
  E.m, E.me = m, B
  startClient(pm)
  E.hud:BindMatch(RS:WaitForChild("Matches"):WaitForChild("Mat1"), "B")
  E.loc = "Gym"
end

function E.StartLobby()
  clearWorld()
  E.mode = "lobby"
  E.m = nil
  local pm = CF.Make("You")
  pm:SetAttribute("__tag_Body", true)
  pm:SetAttribute("Skin", 2)
  local spawn = workspace.World.Lobby.Markers.LobbySpawn
  pm.Parent = workspace
  pm.HumanoidRootPart.CFrame = CFrame.new(spawn._p.CFrame.Position.X, G, spawn._p.CFrame.Position.Z) * spawn._p.CFrame.Rotation
  plr._p.Character = pm
  -- пара «других игроков» для живости: ходят по кругу
  E.npcs = {}
  for i = 1, 3 do
    local n = CF.Make("Npc" .. i); n:SetAttribute("__tag_Body", true); n:SetAttribute("Skin", i % 4 + 1); n.Parent = workspace
    E.npcs[i] = { m = n, a = i * 2.1, r = 10 + i * 6, sp = 5 + i * 3, c = Vector3.new(-20 + i * 14, 0, 8) }
  end
  startClient(pm)
  E.vy, E.h = 0, 0
  E.loc = "Lobby"
end

---------------------------------------------------------------------------------------------
-- Шаг
---------------------------------------------------------------------------------------------
local function processLog()
  E.logi = E.logi or 1
  while E.logi <= #LOG do
    local ev = LOG[E.logi]; E.logi = E.logi + 1
    if ev._to == nil or ev._to == plr then
      for _, h in ipairs({ E.vis, E.ctl, E.camr, E.hud }) do
        local ok, err = pcall(h.OnEvent, h, ev)
        if not ok then print("event error: " .. tostring(err)) end
      end
      if ev.type == "Over" or ev.type == "MatchOver" then E.over = true end
    end
  end
end

-- лобби: ровный пол, стены, прыжок; ввод — стик относительно камеры (как стандартное управление Roblox)
local function lobbyPhysics(dt, mx, my, jump, run, camYaw)
  local root = plr._p.Character.HumanoidRootPart
  -- стик на экране (тот же Input игры) или клавиши — берём сильнейшее
  local mv = E.input:GetMove()
  if mv.Magnitude > math.sqrt(mx * mx + my * my) then mx, my = mv.X, mv.Y end
  run = run or E.input:Sprinting()
  local L = Config.Lobby
  local speed = run and L.RunSpeed or L.WalkSpeed
  local fwd = Vector3.new(-math.sin(camYaw), 0, -math.cos(camYaw))
  local right = Vector3.new(math.cos(camYaw), 0, -math.sin(camYaw))
  local wish = right * mx + fwd * my
  if wish.Magnitude > 1 then wish = wish.Unit end
  local pos = root._p.CFrame.Position
  local look = root._p.CFrame.LookVector
  if wish.Magnitude > 0.05 then look = wish.Unit end
  local np = pos + wish * speed * dt
  local W, D = 150 / 2 - 3, 110 / 2 - 3
  np = Vector3.new(math.clamp(np.X, -W, W), G, math.clamp(np.Z, -D, D))
  if jump and E.h <= 0 then E.vy = L.JumpPower end
  if E.vy ~= 0 or E.h > 0 then
    E.h = E.h + E.vy * dt; E.vy = E.vy - 196.2 * dt
    if E.h <= 0 then E.h, E.vy = 0, 0 end
  end
  root._p.CFrame = CFrame.lookAt(np + Vector3.new(0, E.h, 0), np + Vector3.new(0, E.h, 0) + look)
  for _, n in ipairs(E.npcs) do
    n.a = n.a + dt * n.sp / n.r
    local p = n.c + Vector3.new(math.cos(n.a) * n.r, G, math.sin(n.a) * n.r)
    local t = Vector3.new(-math.sin(n.a), 0, math.cos(n.a))
    n.m.HumanoidRootPart._p.CFrame = CFrame.lookAt(p, p + t)
  end
end

local function solveChars()
  for _, c in ipairs(workspace._c) do
    if c._p.ClassName == "Model" and c:FindFirstChild("Humanoid") then solveJoints(c) end
  end
  local vf = workspace:FindFirstChild("WrestleVisuals")
  if vf then solveJoints(vf) end
end

function E.Step(dt, mx, my, jump, run, camYaw)
  SIM_T = SIM_T + dt
  runQueue()
  if E.mode == "match" then
    for _, p in ipairs(PENDING) do E.m:HandleInput(E.me, p[1], p[2], p[3]) end
    PENDING = {}
    E.m:Update(dt)
    physicsStep(dt)
    processLog()
  else
    PENDING = {}
    lobbyPhysics(dt, mx, my, jump, run, camYaw)
  end
  E.ctl:Update(dt)
  E.hud:Update(dt)
  E.vis:Update(dt)
  E.camr:Update(dt)
  solveChars()
  if E.mode == "lobby" then E.LobbyCam(dt) end
end

-- камера лобби (стандартная камера Roblox — за спиной; правая половина экрана крутит её)
function E.LobbyCam(dt)
  local look = E.input:ConsumeLook()
  E.camYaw = (E.camYaw or 0) - look.X * 0.008
  E.camPitch = math.clamp((E.camPitch or 0.28) + look.Y * 0.005, 0.05, 1.1)
  local root = plr._p.Character.HumanoidRootPart._p.CFrame.Position
  local focus = root + Vector3.new(0, 1.8, 0)
  local d = 14
  local off = Vector3.new(math.sin(E.camYaw) * math.cos(E.camPitch), math.sin(E.camPitch), math.cos(E.camYaw) * math.cos(E.camPitch)) * d
  cam._p.CFrame = CFrame.lookAt(focus + off, focus)
  cam._p.FieldOfView = 70
end
function E.CamYaw() return E.camYaw or 0 end

---------------------------------------------------------------------------------------------
-- Ввод
---------------------------------------------------------------------------------------------
local touches = {}
local guiHit -- функция попадания в кнопки (задаётся в Gui())
local function io(kind, x, y)
  return { UserInputType = Enum.UserInputType.Touch, UserInputState = kind, Position = Vector3.new(x, y, 0), KeyCode = Enum.KeyCode.Unknown }
end
function E.Touch(kind, id, x, y)
  if kind == "begin" then
    local t = io("Begin", x, y)
    touches[id] = t
    local b = guiHit and guiHit(x, y)
    if b then
      t.button = b
      b.InputBegan:Fire(t)
      return
    end
    UIS.TouchStarted:Fire(t, false)
  elseif kind == "move" then
    local t = touches[id]
    if not t then return end
    t.Position = Vector3.new(x, y, 0)
    if not t.button then UIS.TouchMoved:Fire(t, false) end
  else
    local t = touches[id]
    if not t then return end
    touches[id] = nil
    t.Position = Vector3.new(x, y, 0)
    if t.button then
      t.button.InputEnded:Fire(t)
      t.button.Activated:Fire(t)
    end
    UIS.InputEnded:Fire(t)
    UIS.TouchEnded:Fire(t, false)
  end
end
function E.Key(code, down)
  local kc = Enum.KeyCode[code]
  local o = { UserInputType = Enum.UserInputType.Keyboard, KeyCode = kc }
  if down then UIS.InputBegan:Fire(o, false) else UIS.InputEnded:Fire(o, false) end
end
function E.Resize(w, h) cam._p.ViewportSize = Vector2.new(w, h) end

---------------------------------------------------------------------------------------------
-- Выдача в рендер
---------------------------------------------------------------------------------------------
local fmt = string.format
local function col(c) return fmt("%d,%d,%d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)) end
local function shapeOf(p)
  local s = tostring(p._p.Shape or "")
  return s:find("Ball") and 0 or (s:find("Cylinder") and 2 or 1)
end
local function cfStr(cf)
  local m = cf.m
  return fmt("%.3f,%.3f,%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f", cf.p[1], cf.p[2], cf.p[3], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9])
end

-- статичный мир локации: строки "форма|размер|цвет|прозрачность|материал|cframe"
function E.World(loc)
  local out = {}
  for _, p in ipairs(workspace.World[loc]:GetDescendants()) do
    if p:IsA("BasePart") then
      local tr = p._p.Transparency or 0
      if tr < 0.98 and p._p.Name ~= "Ceiling" then
        local s = p._p.Size
        out[#out + 1] = fmt("%d|%.3f,%.3f,%.3f|%s|%.2f|%s|%s", shapeOf(p), s.X, s.Y, s.Z, col(p._p.Color or Color3.new(0.6, 0.6, 0.6)), tr,
          tostring(p._p.Material or ""):match("[^.]+$") or "", cfStr(p._p.CFrame))
      end
    end
  end
  return table.concat(out, "\n")
end

-- подвижные части (тела, судья, эффекты): id|... ; новые части — с описанием
local ids, nextId = {}, 0
local function dynParts(list)
  local function walk(o)
    for _, c in ipairs(o._c) do
      if c._p.ClassName == "Part" or c._p.ClassName == "MeshPart" then list[#list + 1] = c end
      if c._p.Name ~= "World" then walk(c) end
    end
  end
  for _, c in ipairs(workspace._c) do
    if c._p.Name ~= "World" and c._p.ClassName ~= "Camera" then
      if c._p.ClassName == "Part" then list[#list + 1] = c end
      walk(c)
    end
  end
end
function E.Frame()
  local list = {}
  dynParts(list)
  local out = {}
  for _, p in ipairs(list) do
    local id = ids[p]
    if not id then nextId = nextId + 1; id = nextId; ids[p] = id end
    local tr = math.max(p._p.Transparency or 0, p._p.LocalTransparencyModifier or 0)
    local s = p._p.Size
    out[#out + 1] = fmt("%d|%d|%.3f,%.3f,%.3f|%s|%.2f|%s", id, shapeOf(p), s.X, s.Y, s.Z, col(p._p.Color or Color3.new(1, 1, 1)), tr, cfStr(p._p.CFrame))
  end
  local c = cam._p.CFrame
  return cfStr(c) .. "|" .. fmt("%.1f", cam._p.FieldOfView or 70) .. "|" .. (cam._p.CameraType and tostring(cam._p.CameraType) or "") .. "\n" .. table.concat(out, "\n")
end

-- интерфейс: раскладка ScreenGui в прямоугольники и тексты (UDim2, AnchorPoint, UIPadding,
-- UIListLayout, UISizeConstraint, UICorner, UIStroke, UIGradient)
local GUI_CLASSES = { Frame = true, TextLabel = true, TextButton = true, ImageLabel = true, ImageButton = true, ScrollingFrame = true, CanvasGroup = true }
local function esc(s) return (tostring(s):gsub("[\t\n|]", " ")) end
local function nseq(seq)
  if type(seq) == "number" then return fmt("%.2f", seq) end
  if type(seq) ~= "table" or not seq.Keypoints then return "" end
  local r = {}
  for _, k in ipairs(seq.Keypoints) do r[#r + 1] = fmt("%.2f:%.2f", k.Time, k.Value) end
  return table.concat(r, ";")
end
function E.Gui()
  local ops, buttons = {}, {}
  local vs = cam._p.ViewportSize
  local function child(o, cls) for _, c in ipairs(o._c) do if c._p.ClassName == cls then return c end end end
  local function lay(o, px, py, pw, ph, alpha, z)
    local P = o._p
    if P.Visible == false then return end
    local x, y, w, h
    local R = rawget(o, "__rect")
    if R then
      x, y, w, h = R[1], R[2], R[3], R[4]
      rawset(o, "__rect", nil)
    else
      local S = P.Size or UDim2.new()
      w = pw * S.X.Scale + S.X.Offset
      h = ph * S.Y.Scale + S.Y.Offset
      local sc = child(o, "UISizeConstraint")
      if sc then
        local mn, mx = sc._p.MinSize or Vector2.new(0, 0), sc._p.MaxSize or Vector2.new(1e9, 1e9)
        w = math.clamp(w, mn.X, mx.X); h = math.clamp(h, mn.Y, mx.Y)
      end
      local Pp = P.Position or UDim2.new()
      local ap = P.AnchorPoint or Vector2.new(0, 0)
      x = px + pw * Pp.X.Scale + Pp.X.Offset - ap.X * w
      y = py + ph * Pp.Y.Scale + Pp.Y.Offset - ap.Y * h
    end
    local bt = P.BackgroundTransparency or 0
    local a = alpha
    local cr = child(o, "UICorner")
    local rad = 0
    if cr then local r = cr._p.CornerRadius; rad = r and (r.Offset + r.Scale * math.min(w, h)) or 8 end
    local st = child(o, "UIStroke")
    local stroke = ""
    if st and st._p.Enabled ~= false then stroke = fmt("%s;%.1f;%.2f", col(st._p.Color or Color3.new(0, 0, 0)), st._p.Thickness or 1, st._p.Transparency or 0) end
    local gr = child(o, "UIGradient")
    local grad = ""
    if gr and gr._p.Enabled ~= false then grad = fmt("%.0f;%s", gr._p.Rotation or 0, nseq(gr._p.Transparency)) end
    z = z + (P.ZIndex or 1) * 0.001
    if bt < 1 then
      ops[#ops + 1] = fmt("R|%.1f|%.1f|%.1f|%.1f|%s|%.3f|%.1f|%s|%s|%.4f", x, y, w, h, col(P.BackgroundColor3 or Color3.new(1, 1, 1)), (1 - bt) * a, rad, stroke, grad, z)
    end
    if P.Text ~= nil and P.Text ~= "" then
      local tt = P.TextTransparency or 0
      local font = tostring(P.Font or ""):match("[^.]+$") or ""
      local xa = tostring(P.TextXAlignment or ""):match("[^.]+$") or "Center"
      local ya = tostring(P.TextYAlignment or ""):match("[^.]+$") or "Center"
      local pad = child(o, "UIPadding")
      local tx, ty, tw, th = x, y, w, h
      if pad then
        local l, r, t, b = pad._p.PaddingLeft, pad._p.PaddingRight, pad._p.PaddingTop, pad._p.PaddingBottom
        local function u(v, s) return v and (v.Offset + v.Scale * s) or 0 end
        tx = tx + u(l, w); tw = tw - u(l, w) - u(r, w); ty = ty + u(t, h); th = th - u(t, h) - u(b, h)
      end
      local tsc = child(o, "UITextSizeConstraint")
      local maxTs = tsc and tsc._p.MaxTextSize or 0
      ops[#ops + 1] = fmt("T|%.1f|%.1f|%.1f|%.1f|%s|%.3f|%s|%d|%s|%s|%s|%s|%.2f|%d|%.4f", tx, ty, tw, th, col(P.TextColor3 or Color3.new(0, 0, 0)), (1 - tt) * a,
        P.TextScaled and "1" or "0", P.TextSize or 14, font, xa, ya, P.RichText and "1" or "0", P.TextStrokeTransparency or 1, maxTs, z + 0.0005)
      ops[#ops] = ops[#ops] .. "|" .. esc(P.Text)
    end
    if P.ClassName == "TextButton" or P.ClassName == "ImageButton" then
      buttons[#buttons + 1] = { o = o, x = x, y = y, w = w, h = h, z = z }
    end
    -- дети: UIPadding и UIListLayout
    local cx, cy, cw, ch = x, y, w, h
    local pad = child(o, "UIPadding")
    if pad then
      local function u(v, s) return v and (v.Offset + v.Scale * s) or 0 end
      cx = cx + u(pad._p.PaddingLeft, w); cw = cw - u(pad._p.PaddingLeft, w) - u(pad._p.PaddingRight, w)
      cy = cy + u(pad._p.PaddingTop, h); ch = ch - u(pad._p.PaddingBottom, h) - u(pad._p.PaddingTop, h)
    end
    local ll = child(o, "UIListLayout")
    local kids = {}
    for _, c in ipairs(o._c) do if GUI_CLASSES[c._p.ClassName] then kids[#kids + 1] = c end end
    if ll then
      table.sort(kids, function(p1, p2) return (p1._p.LayoutOrder or 0) < (p2._p.LayoutOrder or 0) end)
      local horiz = tostring(ll._p.FillDirection or ""):find("Horizontal") ~= nil
      local padU = ll._p.Padding
      local gap = padU and (padU.Offset + padU.Scale * (horiz and cw or ch)) or 0
      local ha = tostring(ll._p.HorizontalAlignment or ""):match("[^.]+$")
      local cur = horiz and cx or cy
      for _, k in ipairs(kids) do
        if k._p.Visible ~= false then
          local S = k._p.Size or UDim2.new()
          local kw, kh = cw * S.X.Scale + S.X.Offset, ch * S.Y.Scale + S.Y.Offset
          local kx, ky
          if horiz then kx, ky = cur, cy; cur = cur + kw + gap
          else
            ky = cy; kx = cx
            if ha == "Center" then kx = cx + (cw - kw) / 2 elseif ha == "Right" then kx = cx + cw - kw end
            ky = cur; cur = cur + kh + gap
          end
          rawset(k, "__rect", { kx, ky, kw, kh })
          lay(k, kx, ky, kw, kh, a, z)
        end
      end
    else
      for _, k in ipairs(kids) do lay(k, cx, cy, cw, ch, a, z) end
    end
  end
  local origLay = lay
  local guis = {}
  for _, g in ipairs(pg._c) do if g._p.Enabled ~= false then guis[#guis + 1] = g end end
  table.sort(guis, function(a, b) return (a._p.DisplayOrder or 0) < (b._p.DisplayOrder or 0) end)
  for gi, g in ipairs(guis) do
    for _, c in ipairs(g._c) do
      if GUI_CLASSES[c._p.ClassName] then origLay(c, 0, 0, vs.X, vs.Y, 1, gi) end
    end
  end
  table.sort(buttons, function(a, b) return a.z > b.z end)
  guiHit = function(x, y)
    for _, b in ipairs(buttons) do
      if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h and b.o._p.Active ~= false then return b.o end
    end
    return nil
  end
  return table.concat(ops, "\n")
end

function E.Status()
  local m = E.m
  if not m then return "lobby" end
  return fmt("%s|%s|%s", tostring(m.state), tostring(m.score and m.score.A or 0), tostring(m.score and m.score.B or 0))
end
