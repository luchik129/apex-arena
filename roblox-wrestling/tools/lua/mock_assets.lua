-- Clone/GetDescendants and asset loading for sims (world + rigs from the bake generators)
table.find = table.find or function(t, v) for i, x in ipairs(t) do if x == v then return i end end return nil end
local Inst = MockInst
function Inst:GetDescendants()
  local r = {}
  local function walk(o) for _, c in ipairs(o._c) do r[#r + 1] = c; walk(c) end end
  walk(self); return r
end
function Inst:GetFullName() local n, p = self._p.Name, self._p.Parent; while p and p._p.Parent do n = p._p.Name .. "." .. n; p = p._p.Parent end return n end
function Inst:FindFirstAncestorOfClass(c) local p = self._p.Parent while p do if p._p.ClassName == c then return p end p = p._p.Parent end return nil end
function Inst:Clone()
  local map = {}
  local function copy(o)
    local n = setmetatable({ _p = {}, _c = {}, _attr = {} }, getmetatable(o))
    map[o] = n
    for k, v in pairs(o._p) do
      if k ~= "Parent" and not (type(v) == "table" and rawget(v, "fns")) then n._p[k] = v end
    end
    for k, v in pairs(o._attr) do n._attr[k] = v end
    for _, c in ipairs(o._c) do local cc = copy(c); cc._p.Parent = n; table.insert(n._c, cc) end
    return n
  end
  local root = copy(self)
  for o, n in pairs(map) do
    for k, v in pairs(n._p) do if type(v) == "table" and rawget(v, "_p") and map[v] then n._p[k] = map[v] end end
  end
  return root
end
LOADED_ANIMS = 0
function Inst:LoadAnimation(anim)
  LOADED_ANIMS = LOADED_ANIMS + 1
  local t = { IsPlaying = false, Looped = false, Priority = nil, plays = 0 }
  function t:Play() self.IsPlaying = true; self.plays = self.plays + 1 end
  function t:Stop() self.IsPlaying = false end
  return t
end
function loadAssets(Shared)
  local Config = require(Shared.Config); local Locations = require(Shared.Locations)
  local RS = game:GetService("ReplicatedStorage")
  local TOOLS = TOOLS_DIR .. "/bake/"
  local seed = math.random(1, 1e6)
  math.randomseed(20241)
  local WG = dofile(TOOLS .. "worldgen.lua")(Config, Locations)
  if not workspace:FindFirstChild("World") then WG.All(workspace) end
  local RG = dofile(TOOLS .. "riggen.lua")(Shared, Config)
  local rigs = Instance.new("Folder"); rigs.Name = "Rigs"; rigs.Parent = RS
  RG.Wrestler().Parent = rigs; RG.Referee().Parent = rigs
  RG.FX().Parent = RS
  local anims = Instance.new("Folder"); anims.Name = "Animations"; anims.Parent = RS
  for _, n in ipairs({ "Stance", "HandFight", "HighCrotch", "SingleLeg", "DoubleLeg", "Sprawl", "Downblock" }) do
    local a = Instance.new("Animation"); a.Name = n; a.AnimationId = ""; a.Parent = anims
  end
  local cc = Instance.new("ColorCorrectionEffect"); cc.Name = "GymGrade"; cc.Parent = game:GetService("Lighting")
  math.randomseed(seed)
end
local SUPER = { Part = "BasePart", SpawnLocation = "Part", MeshPart = "BasePart", WedgePart = "BasePart", TrussPart = "BasePart",
  BasePart = "PVInstance", Model = "PVInstance", PVInstance = "Instance", SpotLight = "Light", PointLight = "Light", SurfaceLight = "Light",
  Light = "Instance", Motor6D = "JointInstance", Weld = "JointInstance", JointInstance = "Instance",
  TextLabel = "GuiObject", TextButton = "GuiButton", ImageButton = "GuiButton", GuiButton = "GuiObject", Frame = "GuiObject",
  ImageLabel = "GuiObject", GuiObject = "GuiBase2d", ScreenGui = "LayerCollector", SurfaceGui = "LayerCollector", BillboardGui = "LayerCollector",
  LayerCollector = "GuiBase2d", GuiBase2d = "Instance" }
function MockInst:IsA(c)
  local k = self._p.ClassName
  while k do if k == c then return true end k = SUPER[k] end
  return c == "Instance"
end
-- engine-like joint solve: Part1 = Part0 * C0 * Transform * C1^-1 (Weld: no Transform)
function solveJoints(root)
  local joints = {}
  for _, d in ipairs((root or workspace):GetDescendants()) do
    local c = d._p.ClassName
    if (c == "Motor6D" or c == "Weld") and d._p.Part0 and d._p.Part1 then joints[#joints + 1] = d end
  end
  local byPart1 = {}
  for _, j in ipairs(joints) do byPart1[j._p.Part1] = j end
  local done = {}
  local function place(p)
    if done[p] then return end
    done[p] = true
    local j = byPart1[p]
    if not j then return end
    local p0 = j._p.Part0
    place(p0)
    local T = (j._p.ClassName == "Motor6D" and j._p.Transform) or CFrame.new()
    p._p.CFrame = p0._p.CFrame * j._p.C0 * T * j._p.C1:Inverse()
  end
  for _, j in ipairs(joints) do place(j._p.Part1) end
end
NumberSequenceKeypoint = { new = function(t, v) return { Time = t, Value = v } end }
NumberSequence = { new = function(k) return { Keypoints = k } end }
do
  local L = game:GetService("Lighting")
  local f = Instance.new("ColorCorrectionEffect"); f.Name = "Fatigue"; f.Enabled = false; f.Parent = L
end
