-- Very small Roblox mock for server-logic simulation.
math.sign = function(x) if x > 0 then return 1 elseif x < 0 then return -1 end return 0 end
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.xAxis = Vector3.new(1, 0, 0)
warn = function(...) print("WARN", ...) end
SIM_T = 0
LOG = {}
ERRORS = 0

local function enumProxy(path)
  return setmetatable({ __enum = path, Name = path:match("[^.]+$"), Value = 0 }, {
    __index = function(t, k) local v = enumProxy(path .. "." .. k); rawset(t, k, v); return v end,
    __tostring = function() return path end,
  })
end
Enum = enumProxy("Enum")

local Signal = {}
Signal.__index = Signal
function Signal.new() return setmetatable({ fns = {} }, Signal) end
function Signal:Connect(fn) table.insert(self.fns, fn); return { Disconnect = function() end } end
function Signal:Fire(...) for _, f in ipairs(self.fns) do f(...) end end

Instance = {}
local Inst = {}
local PROPS_DEFAULT = {}
Inst.__index = function(o, k)
  local m = Inst[k]
  if m then return m end
  local p = rawget(o, "_p")
  if k == "Position" and p.CFrame and p.ClassName ~= "Frame" and p.ClassName ~= "TextLabel" and p.ClassName ~= "TextButton" then return p.CFrame.Position end
  if p[k] ~= nil then return p[k] end
  local c = o:FindFirstChild(k)
  if c then return c end
  if k == "Parent" or k == "Value" or k == "PrimaryPart" then return nil end
  return nil
end
Inst.__newindex = function(o, k, v)
  local p = rawget(o, "_p")
  if k == "Parent" then
    local old = p.Parent
    if old then for i, c in ipairs(old._c) do if c == o then table.remove(old._c, i) break end end end
    p.Parent = v
    if v then table.insert(v._c, o) end
    return
  end
  if k == "Position" and type(v) == "table" and v.__t == "Vector3" then
    local cf = p.CFrame or CFrame.new()
    p.CFrame = CFrame.new(v.X, v.Y, v.Z) * cf.Rotation
    return
  end
  p[k] = v
end
function Instance.new(cls)
  local o = setmetatable({ _p = { ClassName = cls, Name = cls }, _c = {}, _attr = {} }, Inst)
  if cls == "Part" then o._p.CFrame = CFrame.new(); o._p.Anchored = false; o._p.Size = Vector3.new(1,1,1) end
  if cls == "RemoteEvent" then o._p.OnServerEvent = Signal.new(); o._p.OnClientEvent = Signal.new() end
  if cls == "Humanoid" then o._p.moveDir = Vector3.zero; o._p.WalkSpeed = 16 end
  return o
end
function Inst:FindFirstChild(name) for _, c in ipairs(self._c) do if c._p.Name == name then return c end end return nil end
function Inst:WaitForChild(name) local c = self:FindFirstChild(name); if not c then error("WaitForChild missing " .. tostring(name)) end return c end
function Inst:GetChildren() local r = {} for i, c in ipairs(self._c) do r[i] = c end return r end
function Inst:IsA(c) return self._p.ClassName == c end
function Inst:Destroy() self.Parent = nil; self._p.Destroyed = true end
function Inst:SetAttribute(k, v) self._attr[k] = v end
function Inst:GetAttribute(k) return self._attr[k] end
function Inst:GetAttributeChangedSignal() return Signal.new() end
function Inst:SetNetworkOwner() if self._p.Anchored then error("SetNetworkOwner on anchored part") end end
function Inst:Move(dir) self._p.moveDir = dir end
function Inst:PivotTo(cf) local r = self.PrimaryPart or self:FindFirstChild("HumanoidRootPart"); if r then r.CFrame = cf end end
function Inst:FireAllClients(payload) payload._t = SIM_T; table.insert(LOG, payload) end
function Inst:FireClient(plr, payload) payload._to = plr; table.insert(LOG, payload) end
function Inst:IsDescendantOf() return true end
function Inst:GetServerTimeNow() return SIM_T end
function Inst:Raycast() return nil end

local services = {}
game = {}
function game:GetService(name)
  if not services[name] then
    local s = Instance.new(name)
    s._p.Name = name
    if name == "CollectionService" then
      function s:AddTag(o, t) o._attr["__tag_" .. t] = true end
      function s:RemoveTag(o, t) o._attr["__tag_" .. t] = nil end
      function s:GetTagged() return {} end
    elseif name == "PhysicsService" then
      function s:RegisterCollisionGroup() end
      function s:CollisionGroupSetCollidable() end
    elseif name == "RunService" then
      s._p.Heartbeat = Signal.new()
      function s:IsServer() return true end
    elseif name == "Players" then
      s._p.PlayerAdded = Signal.new(); s._p.PlayerRemoving = Signal.new()
      function s:GetPlayers() return {} end
    end
    services[name] = s
  end
  return services[name]
end
workspace = game:GetService("Workspace")

task = {
  spawn = function(f, ...) f(...) end,
  delay = function(t, f, ...) f(...) end,
  wait = function() end,
}

-- module loading: ModuleScript instances that point to files
local loaded = {}
function makeModule(parent, name, path)
  local m = Instance.new("ModuleScript")
  m.Name = name
  m._p.__path = path
  m.Parent = parent
  return m
end
function require(m)
  if loaded[m] then return loaded[m] end
  local path = m._p.__path
  local env = setmetatable({ script = m }, { __index = _G })
  local f = assert(loadfile(path, "t", env))
  loaded[m] = f()
  return loaded[m]
end

function physicsStep(dt)
  for _, o in ipairs(workspace._c) do
    local hum = o:FindFirstChild("Humanoid")
    local root = o:FindFirstChild("HumanoidRootPart")
    if hum and root and not root._p.Anchored then
      local d = hum._p.moveDir
      if d.Magnitude > 0 then
        root.CFrame = root.CFrame + d.Unit * hum._p.WalkSpeed * dt
      end
    end
  end
end
Color3 = {}
local C3 = {}
C3.__index = C3
function Color3.new(r, g, b) return setmetatable({ R = r, G = g, B = b }, C3) end
function Color3.fromRGB(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function C3:Lerp(o, t) return Color3.new(self.R + (o.R - self.R) * t, self.G + (o.G - self.G) * t, self.B + (o.B - self.B) * t) end
-- client-side extras
local V2 = {}
V2.__index = function(v, k)
  if k == "Magnitude" then return math.sqrt(v.X * v.X + v.Y * v.Y)
  elseif k == "Unit" then local m = math.sqrt(v.X * v.X + v.Y * v.Y); return Vector2.new(v.X / m, v.Y / m) end
  return V2[k]
end
Vector2 = {}
function Vector2.new(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, V2) end
Vector2.zero = Vector2.new(0, 0)
V2.__add = function(a, b) return Vector2.new(a.X + b.X, a.Y + b.Y) end
V2.__sub = function(a, b) return Vector2.new(a.X - b.X, a.Y - b.Y) end
V2.__mul = function(a, b) if type(b) == "number" then return Vector2.new(a.X * b, a.Y * b) end return Vector2.new(a.X * b.X, a.Y * b.Y) end
V2.__div = function(a, b) return Vector2.new(a.X / b, a.Y / b) end
UDim = { new = function(s, o) return { Scale = s, Offset = o } end }
local U2 = {}
U2.__index = U2
U2.__add = function(a, b) return a end
U2.__mul = function(a, b) return a end
UDim2 = {
  new = function(sx, ox, sy, oy) return setmetatable({ X = UDim.new(sx, ox), Y = UDim.new(sy, oy) }, U2) end,
}
UDim2.fromOffset = function(x, y) return UDim2.new(0, x, 0, y) end
UDim2.fromScale = function(x, y) return UDim2.new(x, 0, y, 0) end
TweenInfo = { new = function() return {} end }
RaycastParams = { new = function() return {} end }
math.noise = function(a, b) return math.sin((a or 0) * 1.7 + (b or 0) * 2.3) * 0.5 end
os.clock = os.clock
function Inst:GetPropertyChangedSignal() return Signal.new() end
function Inst:FindFirstChildOfClass(c) for _, x in ipairs(self._c) do if x._p.ClassName == c then return x end end return nil end
function Inst:Connect() return {} end
for _, sig in ipairs({ "InputBegan", "InputEnded", "InputChanged", "TouchStarted", "TouchMoved", "TouchEnded", "Activated", "AncestryChanged", "AttributeChanged", "CharacterAdded" }) do
  local get = Inst.__index
end
local oldIndex = Inst.__index
local SIGNALS = { InputBegan = 1, InputEnded = 1, InputChanged = 1, TouchStarted = 1, TouchMoved = 1, TouchEnded = 1, Activated = 1, AncestryChanged = 1, AttributeChanged = 1, CharacterAdded = 1, OnClientEvent = 1, OnServerEvent = 1, Heartbeat = 1 }
Inst.__index = function(o, k)
  local v = oldIndex(o, k)
  if v == nil and SIGNALS[k] then v = Signal.new(); rawget(o, "_p")[k] = v end
  if v == nil and k == "AbsoluteSize" then v = Vector2.new(60, 60) end
  if v == nil and k == "GetPropertyChangedSignal" then return function() return Signal.new() end end
  return v
end
function Inst:Play() end
function Inst:BulkMoveTo(parts, cfs) for i, p in ipairs(parts) do p._p.CFrame = cfs[i] end; BULK = (BULK or 0) + #parts end
function Inst:PlayLocalSound() end
function Inst:Create() return { Play = function() end } end
function Inst:GetInstanceAddedSignal() return Signal.new() end
function Inst:GetInstanceRemovedSignal() return Signal.new() end
function Inst:SetCoreGuiEnabled() end
function Inst:BindToRenderStep() end
function Inst:VectorToWorldSpace(v) return v end
MockInst = Inst
