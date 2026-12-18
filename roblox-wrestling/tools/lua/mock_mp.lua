-- Multiplayer extensions: coroutine task scheduler, DataStores, Players, JSON.
table.find = table.find or function(t, v) for i, x in ipairs(t) do if x == v then return i end end return nil end
os.clock = function() return SIM_T end
local realtime = os.time
os.time = function() return 1700000000 + math.floor(SIM_T) end
game.JobId = "job1"
local closers = {}
function game:BindToClose(f) table.insert(closers, f) end
function RUN_CLOSE() for _, f in ipairs(closers) do task.spawn(f) end end

local Q = {}
local function resume(co, ...)
  local ok, err = coroutine.resume(co, ...)
  if not ok then ERRORS = ERRORS + 1; print("TASK ERROR", err, debug.traceback(co)) end
end
task = {}
function task.spawn(f, ...) local co = type(f) == "thread" and f or coroutine.create(f); resume(co, ...); return co end
function task.defer(f, ...) local a = table.pack(...); table.insert(Q, { t = SIM_T, co = coroutine.create(f), a = a }) end
function task.delay(t, f, ...) local a = table.pack(...); table.insert(Q, { t = SIM_T + (t or 0), co = coroutine.create(f), a = a }) end
function task.wait(t)
  local co, main = coroutine.running()
  if main or not coroutine.isyieldable() then return 0 end
  table.insert(Q, { t = SIM_T + (t or 0.03), co = co, a = table.pack() })
  coroutine.yield()
  return t
end
function task.cancel() end
function runTasks()
  local due, keep = {}, {}
  for _, e in ipairs(Q) do if e.t <= SIM_T then due[#due + 1] = e else keep[#keep + 1] = e end end
  Q = keep
  table.sort(due, function(a, b) return a.t < b.t end)
  for _, e in ipairs(due) do if coroutine.status(e.co) == "suspended" then resume(e.co, table.unpack(e.a, 1, e.a.n)) end end
end

-- JSON
local function enc(v)
  local t = type(v)
  if t == "table" then
    if v._p then return '"<inst>"' end
    if #v > 0 or next(v) == nil then local r = {} for i, x in ipairs(v) do r[i] = enc(x) end return "[" .. table.concat(r, ",") .. "]" end
    local r = {} for k, x in pairs(v) do r[#r + 1] = string.format("%q:%s", tostring(k), enc(x)) end return "{" .. table.concat(r, ",") .. "}"
  elseif t == "string" then return string.format("%q", v)
  elseif t == "nil" then return "null" end
  return tostring(v)
end
JSON_ENCODE = enc

-- deep copy (datastore serialization)
local function dc(v) if type(v) ~= "table" then return v end local r = {} for k, x in pairs(v) do r[k] = dc(x) end return r end

DS_FAIL = false
local stores, ostores = {}, {}
local svcIndex = MockInst.__index
local oldGet = game.GetService
function game:GetService(name)
  local s = oldGet(self, name)
  if rawget(s, "_mp") then return s end
  rawset(s, "_mp", true)
  if name == "DataStoreService" then
    function s:GetDataStore(n)
      stores[n] = stores[n] or { data = {} }
      local st = stores[n]
      return {
        UpdateAsync = function(_, key, fn) if DS_FAIL then error("DS down") end local out = fn(dc(st.data[key])); if out ~= nil then st.data[key] = dc(out) end return out end,
        GetAsync = function(_, key) return dc(st.data[key]) end,
        SetAsync = function(_, key, v) st.data[key] = dc(v) end,
        _st = st,
      }
    end
    function s:GetOrderedDataStore(n)
      ostores[n] = ostores[n] or {}
      local st = ostores[n]
      return {
        SetAsync = function(_, key, v) if DS_FAIL then error("DS down") end assert(type(v) == "number" and v == math.floor(v), "ordered value must be integer: " .. tostring(v)); st[key] = v end,
        GetSortedAsync = function(_, asc, n2)
          local arr = {} for k, v in pairs(st) do arr[#arr + 1] = { key = k, value = v } end
          table.sort(arr, function(a, b) if asc then return a.value < b.value end return a.value > b.value end)
          local page = {} for i = 1, math.min(n2, #arr) do page[i] = arr[i] end
          return { GetCurrentPage = function() return page end, IsFinished = true }
        end,
      }
    end
    DS_STORES, DS_OSTORES = stores, ostores
  elseif name == "HttpService" then
    function s:JSONEncode(v) return enc(v) end
    function s:JSONDecode() return {} end
  elseif name == "RunService" then
    function s:IsStudio() return false end
    function s:IsClient() return false end
  elseif name == "CollectionService" then
    function s:HasTag(o, t) return o._attr["__tag_" .. t] == true end
  elseif name == "Players" then
    PLAYERS = {}
    function s:GetPlayers() local r = {} for _, p in ipairs(PLAYERS) do if p.Parent then r[#r + 1] = p end end return r end
    function s:GetPlayerByUserId(id) for _, p in ipairs(PLAYERS) do if p.UserId == id and p.Parent then return p end end return nil end
    function s:GetPlayerFromCharacter(c) for _, p in ipairs(PLAYERS) do if p.Character == c then return p end end return nil end
    function s:GetNameFromUserIdAsync(id) return "User" .. id end
  end
  return s
end
for _, n in ipairs({ "DataStoreService", "HttpService", "RunService", "CollectionService", "Players" }) do game:GetService(n) end

function MockInst:FindFirstAncestorOfClass(c)
  local p = self._p.Parent
  while p do if p._p.ClassName == c then return p end p = p._p.Parent end
  return nil
end
function MockInst:GetDescendants()
  local r = {}
  local function walk(o) for _, c in ipairs(o._c) do r[#r + 1] = c; walk(c) end end
  walk(self); return r
end
function MockInst:ClearAllChildren() for _, c in ipairs(self:GetChildren()) do c:Destroy() end end
function MockInst:GetPivot() local r = self.PrimaryPart or self:FindFirstChild("HumanoidRootPart"); return r and r.CFrame or self._p.CFrame or CFrame.new() end
function MockInst:IsDescendantOf(a) local p = self._p.Parent while p do if p == a then return true end p = p._p.Parent end return false end

-- attribute signals that actually fire
local attrSig = {}
local oldSet = MockInst.SetAttribute
function MockInst:SetAttribute(k, v)
  local old = self._attr[k]
  oldSet(self, k, v)
  local m = attrSig[self]
  if m and m[k] and old ~= v then m[k]:Fire() end
end
local SigCls
function MockInst:GetAttributeChangedSignal(k)
  attrSig[self] = attrSig[self] or {}
  if not attrSig[self][k] then
    local sig = { fns = {} }
    function sig:Connect(f) table.insert(self.fns, f); return { Disconnect = function() end } end
    function sig:Fire(...) for _, f in ipairs(self.fns) do f(...) end end
    attrSig[self][k] = sig
  end
  return attrSig[self][k]
end

-- extra lazily-created signals
local idx = MockInst.__index
local EXTRA = { PreSimulation = 1, Stepped = 1, Touched = 1, Triggered = 1, PlayerAdded = 1, PlayerRemoving = 1, Changed = 1, MouseButton1Click = 1 }
MockInst.__index = function(o, k)
  local v = idx(o, k)
  if v == nil and EXTRA[k] then
    local sig = { fns = {} }
    function sig:Connect(f) table.insert(self.fns, f); return { Disconnect = function() end } end
    function sig:Fire(...) for _, f in ipairs(self.fns) do f(...) end end
    rawget(o, "_p")[k] = sig; v = sig
  end
  return v
end

-- Players
local CFMOD
function makePlayer(id, name)
  local Players = game:GetService("Players")
  local p = Instance.new("Player")
  p.Name = name; p.DisplayName = name; p.UserId = id
  p.Parent = Players
  function p:LoadCharacter()
    if self.Character then self.Character:Destroy() end
    local m = game:GetService("ReplicatedStorage").Rigs.Wrestler:Clone() -- как StarterCharacter
    m.Name = name
    m.Parent = workspace
    self.Character = m
    self.CharacterAdded:Fire(m)
  end
  table.insert(PLAYERS, p)
  return p
end
function removePlayer(p)
  local Players = game:GetService("Players")
  Players.PlayerRemoving:Fire(p)
  p.Parent = nil
  if p.Character then p.Character:Destroy() end
end
