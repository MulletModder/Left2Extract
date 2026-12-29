-- Left2Extract native runtime: the 3DS Maker script helpers, rebuilt in Lua.
-- Lists are 0-based tables with an explicit length field `n`.
local floor, sqrt_, abs_, min_, max_ = math.floor, math.sqrt, math.abs, math.min, math.max
local rad, deg = math.pi / 180, 180 / math.pi
local msin, mcos, matan = math.sin, math.cos, math.atan
local random = math.random

function L(t)
  local n = #t
  local r = { n = n }
  for i = 1, n do r[i - 1] = t[i] end
  return r
end
function len(t)
  if type(t) == 'string' then return #t end
  return t.n or 0
end
function add(t, v)
  local n = t.n or 0
  t[n] = v
  t.n = n + 1
end
function del(t, i)
  local n = t.n or 0
  if i < 0 or i >= n then return end
  for k = i, n - 2 do t[k] = t[k + 1] end
  t[n - 1] = nil
  t.n = n - 1
end
function sin(a) return msin(a * rad) end
function cos(a) return mcos(a * rad) end
function atan2(y, x) return matan(y, x) * deg end
function sqrt(v) if v <= 0 then return 0 end return sqrt_(v) end
abs = abs_
min = min_
max = max_
function flr(v) return floor(v) end
function rnd(n) return random() * (n or 1) end
function irnd(a, b) return random(floor(a), floor(b)) end
function clamp(v, a, b) if v < a then return a end if v > b then return b end return v end
function dist2d(x0, z0, x1, z1) local dx, dz = x1 - x0, z1 - z0 return sqrt_(dx * dx + dz * dz) end
function upper(s) return string.upper(s) end
