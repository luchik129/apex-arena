-- Minimal Roblox Vector3/CFrame shim for offline testing of shared modules.
math.atan2 = function(y, x) return math.atan(y, x) end
local sqrt, sin, cos, abs = math.sqrt, math.sin, math.cos, math.abs

math.clamp = function(x, a, b) if x < a then return a elseif x > b then return b end return x end

Vector3 = {}
local V3 = {}
V3.__index = function(v, k)
  if k == "X" then return rawget(v, 1) elseif k == "Y" then return rawget(v, 2) elseif k == "Z" then return rawget(v, 3)
  elseif k == "Magnitude" then return sqrt(v[1]*v[1]+v[2]*v[2]+v[3]*v[3])
  elseif k == "Unit" then local m = sqrt(v[1]*v[1]+v[2]*v[2]+v[3]*v[3]); if m == 0 then return Vector3.new(0/0,0/0,0/0) end return Vector3.new(v[1]/m, v[2]/m, v[3]/m)
  end
  return V3[k]
end
local function nv(x, y, z) return setmetatable({x, y, z, __t = "Vector3"}, V3) end
function Vector3.new(x, y, z) return nv(x or 0, y or 0, z or 0) end
Vector3.zero = nv(0, 0, 0)
V3.__add = function(a, b) return nv(a[1]+b[1], a[2]+b[2], a[3]+b[3]) end
V3.__sub = function(a, b) return nv(a[1]-b[1], a[2]-b[2], a[3]-b[3]) end
V3.__mul = function(a, b)
  if type(a) == "number" then return nv(b[1]*a, b[2]*a, b[3]*a) end
  if type(b) == "number" then return nv(a[1]*b, a[2]*b, a[3]*b) end
  return nv(a[1]*b[1], a[2]*b[2], a[3]*b[3])
end
V3.__div = function(a, b) if type(b) == "number" then return nv(a[1]/b, a[2]/b, a[3]/b) end return nv(a[1]/b[1], a[2]/b[2], a[3]/b[3]) end
V3.__unm = function(a) return nv(-a[1], -a[2], -a[3]) end
V3.__eq = function(a, b) return a[1]==b[1] and a[2]==b[2] and a[3]==b[3] end
V3.__tostring = function(a) return string.format("(%.2f,%.2f,%.2f)", a[1], a[2], a[3]) end
function V3.Dot(a, b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
function V3.Cross(a, b) return nv(a[2]*b[3]-a[3]*b[2], a[3]*b[1]-a[1]*b[3], a[1]*b[2]-a[2]*b[1]) end
function V3.Lerp(a, b, t) return nv(a[1]+(b[1]-a[1])*t, a[2]+(b[2]-a[2])*t, a[3]+(b[3]-a[3])*t) end

CFrame = {}
local CF = {}
-- layout: p = {x,y,z}, m = {r00,r01,r02,r10,r11,r12,r20,r21,r22}
local function ncf(px, py, pz, m) return setmetatable({p = {px, py, pz}, m = m, __t = "CFrame"}, CF) end
local function mmul(a, b)
  return {
    a[1]*b[1]+a[2]*b[4]+a[3]*b[7], a[1]*b[2]+a[2]*b[5]+a[3]*b[8], a[1]*b[3]+a[2]*b[6]+a[3]*b[9],
    a[4]*b[1]+a[5]*b[4]+a[6]*b[7], a[4]*b[2]+a[5]*b[5]+a[6]*b[8], a[4]*b[3]+a[5]*b[6]+a[6]*b[9],
    a[7]*b[1]+a[8]*b[4]+a[9]*b[7], a[7]*b[2]+a[8]*b[5]+a[9]*b[8], a[7]*b[3]+a[8]*b[6]+a[9]*b[9],
  }
end
local I = {1,0,0, 0,1,0, 0,0,1}
CF.__index = function(c, k)
  local m, p = c.m, c.p
  if k == "Position" then return nv(p[1], p[2], p[3])
  elseif k == "X" then return p[1] elseif k == "Y" then return p[2] elseif k == "Z" then return p[3]
  elseif k == "Rotation" then return ncf(0, 0, 0, m)
  elseif k == "LookVector" then return nv(-m[3], -m[6], -m[9])
  elseif k == "RightVector" then return nv(m[1], m[4], m[7])
  elseif k == "UpVector" then return nv(m[2], m[5], m[8])
  end
  return CF[k]
end
function CFrame.new(x, y, z)
  if x == nil then return ncf(0, 0, 0, I) end
  if type(x) == "table" then return ncf(x[1], x[2], x[3], I) end
  return ncf(x, y, z, I)
end
CFrame.identity = CFrame.new()
local function Rx(a) local c, s = cos(a), sin(a) return {1,0,0, 0,c,-s, 0,s,c} end
local function Ry(a) local c, s = cos(a), sin(a) return {c,0,s, 0,1,0, -s,0,c} end
local function Rz(a) local c, s = cos(a), sin(a) return {c,-s,0, s,c,0, 0,0,1} end
function CFrame.Angles(rx, ry, rz) return ncf(0, 0, 0, mmul(mmul(Rx(rx), Ry(ry)), Rz(rz))) end
function CFrame.fromMatrix(pos, vx, vy, vz)
  vz = vz or vx:Cross(vy)
  return ncf(pos[1], pos[2], pos[3], {vx[1], vy[1], vz[1], vx[2], vy[2], vz[2], vx[3], vy[3], vz[3]})
end
function CFrame.lookAt(a, b)
  local look = (b - a).Unit
  local right = look:Cross(nv(0,1,0)).Unit
  local up = right:Cross(look)
  return CFrame.fromMatrix(a, right, up, -look)
end
CF.__mul = function(a, b)
  if b.__t == "Vector3" then
    local m, p = a.m, a.p
    return nv(m[1]*b[1]+m[2]*b[2]+m[3]*b[3]+p[1], m[4]*b[1]+m[5]*b[2]+m[6]*b[3]+p[2], m[7]*b[1]+m[8]*b[2]+m[9]*b[3]+p[3])
  end
  local m, p = a.m, a.p
  local q = b.p
  return ncf(m[1]*q[1]+m[2]*q[2]+m[3]*q[3]+p[1], m[4]*q[1]+m[5]*q[2]+m[6]*q[3]+p[2], m[7]*q[1]+m[8]*q[2]+m[9]*q[3]+p[3], mmul(m, b.m))
end
CF.__add = function(a, v) return ncf(a.p[1]+v[1], a.p[2]+v[2], a.p[3]+v[3], a.m) end
CF.__sub = function(a, v) return ncf(a.p[1]-v[1], a.p[2]-v[2], a.p[3]-v[3], a.m) end
function CF.Inverse(c)
  local m, p = c.m, c.p
  local t = {m[1], m[4], m[7], m[2], m[5], m[8], m[3], m[6], m[9]}
  return ncf(-(t[1]*p[1]+t[2]*p[2]+t[3]*p[3]), -(t[4]*p[1]+t[5]*p[2]+t[6]*p[3]), -(t[7]*p[1]+t[8]*p[2]+t[9]*p[3]), t)
end
function CF.PointToObjectSpace(c, v) return c:Inverse() * v end
function CF.VectorToObjectSpace(c, v) return c.Rotation:Inverse() * v end
function CF.VectorToWorldSpace(c, v) return c.Rotation * v end
function CF.PointToWorldSpace(c, v) return c * v end
function CF.ToObjectSpace(c, o) return c:Inverse() * o end
local function toQuat(m)
  local tr = m[1] + m[5] + m[9]
  local w, x, y, z
  if tr > 0 then
    local s = sqrt(tr + 1) * 2
    w = 0.25 * s; x = (m[8] - m[6]) / s; y = (m[3] - m[7]) / s; z = (m[4] - m[2]) / s
  elseif m[1] > m[5] and m[1] > m[9] then
    local s = sqrt(1 + m[1] - m[5] - m[9]) * 2
    w = (m[8] - m[6]) / s; x = 0.25 * s; y = (m[2] + m[4]) / s; z = (m[3] + m[7]) / s
  elseif m[5] > m[9] then
    local s = sqrt(1 + m[5] - m[1] - m[9]) * 2
    w = (m[3] - m[7]) / s; x = (m[2] + m[4]) / s; y = 0.25 * s; z = (m[6] + m[8]) / s
  else
    local s = sqrt(1 + m[9] - m[1] - m[5]) * 2
    w = (m[4] - m[2]) / s; x = (m[3] + m[7]) / s; y = (m[6] + m[8]) / s; z = 0.25 * s
  end
  return w, x, y, z
end
local function fromQuat(w, x, y, z)
  return {
    1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w),
    2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w),
    2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y),
  }
end
function CF.Lerp(a, b, t)
  local w1, x1, y1, z1 = toQuat(a.m)
  local w2, x2, y2, z2 = toQuat(b.m)
  local d = w1*w2 + x1*x2 + y1*y2 + z1*z2
  if d < 0 then w2, x2, y2, z2, d = -w2, -x2, -y2, -z2, -d end
  local w, x, y, z
  if d > 0.9995 then
    w, x, y, z = w1+(w2-w1)*t, x1+(x2-x1)*t, y1+(y2-y1)*t, z1+(z2-z1)*t
  else
    local th = math.acos(d)
    local s1, s2 = sin((1-t)*th)/sin(th), sin(t*th)/sin(th)
    w, x, y, z = w1*s1+w2*s2, x1*s1+x2*s2, y1*s1+y2*s2, z1*s1+z2*s2
  end
  local n = sqrt(w*w+x*x+y*y+z*z)
  w, x, y, z = w/n, x/n, y/n, z/n
  return ncf(a.p[1]+(b.p[1]-a.p[1])*t, a.p[2]+(b.p[2]-a.p[2])*t, a.p[3]+(b.p[3]-a.p[3])*t, fromQuat(w, x, y, z))
end

function typeof(v)
  if type(v) == "table" and v.__t then return v.__t end
  return type(v)
end
