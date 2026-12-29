ROOT = os.getenv('L2E_ROOT') or '.'
local lua_print = print
local lua_load = load
local held, pressed = {}, {}
local cx, cy, sx, sy = 0, 0, 0, 0
local RET = {
  btn=function(k) return held[k] or false end, btnp=function(k) return pressed[k] or false end,
  stick_x=function() return sx end, stick_y=function() return sy end, cstick_x=function() return cx end, cstick_y=function() return cy end,
  touch_tap=function() return false end, rgba=function(r,g,b,a) return 0x100000000 | math.floor(a or 255) << 24 end,
  map_collide=function(x,y,z,dx,dy,dz) return x+dx, 0, z+dz, true, false, false end,
  map_raycast=function(x,y,z,dx,dy,dz,m) return false,0,0,0,m end,
  last_muzzle=function() return 1,1,1 end, char_muzzle=function(w,x,y,z) return x,y+1.3,z end,
  world_to_screen=function() return 200,120,true end, load=function() return 0 end, save_exists=function() return false end,
  tris_drawn=function() return 0 end, draw_char=function() return 0 end,
}
dofile(ROOT .. '/tests/spec.lua')
for name, sp in pairs(SPEC) do
  _G[name] = function(...)
    local a = table.pack(...)
    for i, t in pairs(sp) do
      local v, ty = a[i], type(a[i])
      local ok = (t == 'any') or (t == 'num' and ty == 'number') or (t == 'optnum' and (ty == 'number' or ty == 'nil'))
        or ((t == 'str' or t == 'text') and (ty == 'string' or ty == 'number')) or (t == 'optstr' and (ty == 'string' or ty == 'number' or ty == 'nil'))
      if not ok then error(('bad argument #%d to %s (%s expected, got %s)'):format(i, name, t, ty), 2) end
    end
    if RET[name] then return RET[name](...) end
  end
end
for k, v in pairs({A=1,B=2,X=1024,Y=2048,L=512,R=256,ZL=1<<14,ZR=1<<15,START=8,SELECT=4,UP=64,DOWN=128,LEFT=32,RIGHT=16}) do _G['KEY_'..k] = v end
for _, s in ipairs{"runtime", "world", "player", "infected", "director", "render", "hud", "menu", "mall", "credits", "throwables", "bots", "game", "patches", "coop"} do dofile(ROOT .. '/romfs/scripts/' .. s .. '.lua') end
init()
-- script: list of {frames, keys..., sx,sy,cx,cy}
local seed = tonumber(ARG1 or '1'); math.randomseed(seed)
local plan = lua_load('return ' .. (ARG2 or '{}'))()
local fr = 0
local function step(n, keys, s, c)
  for i = 1, n do
    pressed = {}; local nh = {}
    for _, k in ipairs(keys or {}) do nh[k] = true; if not held[k] then pressed[k] = true end end
    held = nh; sx, sy = s and s[1] or 0, s and s[2] or 0; cx, cy = c and c[1] or 0, c and c[2] or 0
    local ok, e = pcall(update); if not ok then lua_print('UPDATE ERR frame ' .. fr .. ': ' .. e); os.exit(1) end
    ok, e = pcall(draw_top); if not ok then lua_print('DRAW_TOP ERR frame ' .. fr .. ' app ' .. tostring(app) .. ': ' .. e); os.exit(1) end
    ok, e = pcall(draw_bottom); if not ok then lua_print('DRAW_BOTTOM ERR frame ' .. fr .. ': ' .. e); os.exit(1) end
    fr = fr + 1
  end
end
for _, p in ipairs(plan) do step(p[1], p[2], p[3], p[4]) end
-- random play
local K = {KEY_A, KEY_B, KEY_X, KEY_Y, KEY_L, KEY_R, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ZL, KEY_ZR}
for i = 1, tonumber(os.getenv('RANDN') or '3000') do
  local keys = {}
  for _, k in ipairs(K) do if math.random() < 0.15 then keys[#keys+1] = k end end
  step(math.random(1, 20), keys, {math.random()*2-1, math.random()*2-1}, math.random() < 0.3 and {math.random()*2-1, math.random()*2-1} or nil)
end
lua_print('ok frames', fr, 'app', app, 'game_state', game_state)
