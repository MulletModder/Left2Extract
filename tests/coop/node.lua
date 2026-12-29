-- one simulated console: the real scripts, checked drawing stubs, the fake network
held, pressed, PAD_X, PAD_Y, PAD_CX, PAD_CY = {}, {}, 0, 0, 0, 0
PADS = {}
SNDS, PRINTS = {}, {}
NET, SAVED = 0, {}
lua_load, lua_print = load, print
local RET = {
  btn = function(k) return held[k] or false end, btnp = function(k) return pressed[k] or false end,
  stick_x = function() return PAD_X end, stick_y = function() return PAD_Y end, cstick_x = function() return PAD_CX end, cstick_y = function() return PAD_CY end,
  touch_tap = function() return false end, rgba = function(r, g, b, a) return 0x100000000 | math.floor(a or 255) << 24 end,
  map_load = c_map_load, map_collide = c_map_collide, map_raycast = c_map_raycast,
  last_muzzle = function() return 1, 1, 1 end, char_muzzle = function(w, x, y, z) return x, y + 1.3, z end,
  world_to_screen = function() return 200, 120, true end, load = function(k) return SAVED[k] or 0 end, save_exists = function(k) return SAVED[k] ~= nil end,
  save = function(k, v) SAVED[k] = v end, tris_drawn = function() return 0 end, draw_char = function() return 0 end,
  sfx = function(n) SNDS[n] = (SNDS[n] or 0) + 1 end, print = function(t) PRINTS[tostring(t)] = true end, print_center = function(t) PRINTS[tostring(t)] = true end,
  net_open = function(k, h) while c_net_recv(1e9) do end NET = h and 2 or 1 return true end, net_close = function() NET = 0 end, net_status = function() return NET, "" end,
  net_code = function() return "" end, net_rooms = function() return {"HOST|1|1|" .. VERSION} end, net_join = function() NET = 2 return true end,
  net_send = function(p, d) if NET == 2 then c_net_send(p, d) end end, net_recv = function() if NET == 2 then return c_net_recv() end end,
  net_address = function() return "127.0.0.1" end, net_server = function() return "" end, net_name = function() return "P" .. NODE end,
}
local real = {}
if REALNET then
  for k in pairs(_G) do if type(k) == "string" and k:sub(1, 4) == "net_" and k ~= "net_name" then real[k] = _G[k] RET[k] = nil end end
end
dofile("tests/spec.lua")
for k in pairs(real) do SPEC[k] = nil end
for name, sp in pairs(SPEC) do
  _G[name] = function(...)
    local a = table.pack(...)
    for i, t in pairs(sp) do
      local v, ty = a[i], type(a[i])
      local ok = t == "any" or (t == "num" and ty == "number") or (t == "optnum" and (ty == "number" or ty == "nil"))
        or ((t == "str" or t == "text") and (ty == "string" or ty == "number")) or (t == "optstr" and (ty == "string" or ty == "number" or ty == "nil"))
      if not ok then error(("bad argument #%d to %s (%s expected, got %s)"):format(i, name, t, ty), 2) end
    end
    if RET[name] then return RET[name](...) end
  end
end
for k, v in pairs({A = 1, B = 2, X = 1024, Y = 2048, L = 512, R = 256, ZL = 1 << 14, ZR = 1 << 15, START = 8, SELECT = 4, UP = 64, DOWN = 128, LEFT = 32, RIGHT = 16}) do _G["KEY_" .. k] = v end
for _, s in ipairs{"runtime", "world", "player", "infected", "director", "render", "hud", "menu", "mall", "credits", "throwables", "bots", "game", "patches", "coop"} do dofile("romfs/scripts/" .. s .. ".lua") end
-- packet handlers run under pcall in the game; here a bad packet must be loud
local pc = pcall
PKT_ERR = nil
function pcall(f, ...) local r = table.pack(xpcall(f, debug.traceback, ...)) if not r[1] then PKT_ERR = PKT_ERR or r[2] end return table.unpack(r, 1, r.n) end
init()
function keys(...) KEYS_ = {...} end
KEYS_ = {}
function step()
  pressed = {}
  local nh = {}
  for _, k in ipairs(KEYS_) do nh[k] = true if not held[k] then pressed[k] = true end end
  held = nh
  local ok, e = xpcall(update, debug.traceback)
  if not ok then error(e, 0) end
  PRINTS = {}
  draw_top()
  draw_bottom()
  if PKT_ERR then error(PKT_ERR) end
end
function tap(k) TAP = k end
-- test hooks into coop.lua's locals
local function up(f, name) for i = 1, 200 do local k, v = debug.getupvalue(f, i) if not k then return end if k == name then return v end end end
local hurt = up(bot_damage, "hurt_who")
local get, HUM = up(nearest_human, "get"), up(nearest_human, "human")
local ctx = function() return up(get, "CTX") end
function HURT(w, a) hurt(w, a) end
function HUMAN(w) return HUM(w) end
function get_pos(w) return get(w, "px"), get(w, "py"), get(w, "pz") end
function PLACE(w, x, y, z)
  if w == -1 then px, py, pz, pvy = x, y, z, 0 p_floor = floor_of(y) return end
  local c = ctx()[w]
  c.px, c.py, c.pz, c.pvy, c.p_floor = x, y, z, 0, floor_of(y)
end
function THROW(w, k) if w == -1 then throwable = k elseif HUM(w) then ctx()[w].throwable = k end end
