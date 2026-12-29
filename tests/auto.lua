ROOT = os.getenv('L2E_ROOT') or '.'
-- scenario runner: drives every mode to its end with an objective-seeking "player"
local lua_print, lua_load = print, load
local held, pressed = {}, {}
local sx, sy, cx, cy = 0, 0, 0, 0
local RET = {
  btn=function(k) return held[k] or false end, btnp=function(k) return pressed[k] or false end,
  stick_x=function() return sx end, stick_y=function() return sy end, cstick_x=function() return cx end, cstick_y=function() return cy end,
  touch_tap=function() return false end, rgba=function(r,g,b,a) return 0x100000000 | math.floor(a or 255) << 24 end,
  map_collide=function(x,y,z,dx,dy,dz) return x+dx, y, z+dz, true, false, false end,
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
-- report reads of globals that were never assigned (after loading)
local undefined = {}
setmetatable(_G, {__index = function(t, k) if not undefined[k] then undefined[k] = debug.traceback('', 2):match('\n%s*([^\n]+)') end return nil end})
init()
CNT = {}
for _, fn in ipairs{'ignite', 'land_projectile', 'spawn_juggernaut', 'damage_zombie'} do
  local raw = _G[fn]
  _G[fn] = function(...) CNT[fn] = (CNT[fn] or 0) + 1 return raw(...) end
end
EARLYJUGG = 0
local si = spawn_infected
spawn_infected = function(t, ...) if t == T_JUGGERNAUT and game_mode == 0 and not radio_called then EARLYJUGG = EARLYJUGG + 1 end return si(t, ...) end
local wts = world_to_screen
world_to_screen = function(...) CNT.w2s = (CNT.w2s or 0) + 1 return wts(...) end
local fr = 0
local function frame_(keys, s, c)
  pressed = {}; local nh = {}
  for _, k in ipairs(keys or {}) do nh[k] = true; if not held[k] then pressed[k] = true end end
  held = nh; sx, sy = s and s[1] or 0, s and s[2] or 0; cx, cy = c and c[1] or 0, c and c[2] or 0
  for _, f in ipairs{'update', 'draw_top', 'draw_bottom'} do
    local ok, e = pcall(_G[f])
    if not ok then lua_print(('ERR %s frame %d app %s state %s: %s'):format(f, fr, tostring(app), tostring(game_state), e)); os.exit(1) end
  end
  fr = fr + 1
end
local function run(n, keys, s, c) for i = 1, n do frame_(keys, s, c) end end
local MODE, GOD, BOTS = tonumber(ARG1 or '0'), (ARG2 ~= 'die'), 0
-- title -> pick mode -> loadout
run(60)
for i = 1, MODE do run(2, {KEY_DOWN}) run(2) end
run(2, {KEY_A}) run(10)
if os.getenv('EASY') then run(2, {KEY_Y}) run(2) end
if os.getenv('NOBARS') then run(2, {KEY_X}) run(2) end
if os.getenv('BOTS') then for i = 1, tonumber(os.getenv('BOTS')) do run(2, {KEY_L}) run(2) end end
run(2, {KEY_A}) run(10)
run(250)    -- loading screen auto-advances
assert(app == APP_PLAY, 'not in play after loading, app=' .. tostring(app))
-- pause menu round-trip
run(2, {KEY_START}) run(20) run(2, {KEY_START}) run(5)
local seen, phases = {}, {}
local limit = tonumber(os.getenv('FRAMES') or '60000')
local n = 0
while n < limit do
  n = n + 1
  if app == APP_PLAY and game_state == 0 then
    if GOD then hp = 100 elseif n % 6000 == 3000 then damage_player(999) end
    if game_mode == 0 and n % 30 == 0 then
      local tx, tz = objective_target()
      px, pz = tx + 0.3, tz + 0.3
      py = obj_y or 0
    end
  end
  local keys = {}
  if n % 240 > 3 then keys = {KEY_A} end
  local near_obj = (prompt or "") ~= ""
  if not near_obj then
    if n % 7 == 0 then keys[#keys + 1] = KEY_R end
    if n % 53 == 0 then keys[#keys + 1] = KEY_B end
    if n % 97 == 0 then keys[#keys + 1] = KEY_X end
    if n % 211 == 0 then keys[#keys + 1] = KEY_Y end
    if n % 401 == 0 then keys[#keys + 1] = KEY_RIGHT end
    if n % 503 == 0 then keys[#keys + 1] = KEY_DOWN end
    if n % 601 == 0 then keys[#keys + 1] = KEY_UP end
    if n % 13 == 0 then keys[#keys + 1] = KEY_L end
  end
  if app == APP_PLAY and game_state == 0 then
    if n % 700 == 0 then throwable = 1 + (n // 700) % 3 end
    if n % 700 == 2 then keys[#keys + 1] = KEY_RIGHT end
    if n % 4000 == 1500 then spawn_juggernaut() end
    if n % 900 == 450 and len(zombies) > 0 then ignite(zombies[0]) end
  end
  if os.getenv('POP') and n % 1500 == 0 and app == APP_PLAY then
    local idle, chase, far = 0, 0, 0
    for i = 0, len(zombies) - 1 do
      local z = zombies[i]
      if z[ST] == S_IDLE then idle = idle + 1 elseif z[ST] == S_CHASE then chase = chase + 1 end
      if dist2d(px, pz, z[ZX], z[ZZ]) > 40 then far = far + 1 end
    end
    lua_print(('n=%d total=%d idle=%d chase=%d far40=%d phase=%s'):format(n, len(zombies), idle, chase, far, tostring(ai_phase)))
  end
  if os.getenv('DBG') and n % 2000 == 0 then lua_print(n, px, pz, py, prompt, power_on, have_case, radio_called, relays_done, interact_t) end
  frame_(keys, (not near_obj) and {math.sin(n * 0.01), math.cos(n * 0.013)} or nil, (n % 300 < 100) and {math.cos(n * 0.05), math.sin(n * 0.05)} or nil)
  local tag = ('app%s/gs%s'):format(tostring(app), tostring(game_state))
  seen[tag] = (seen[tag] or 0) + 1
  if app == APP_PLAY and n % 500 == 0 then
    local ch, far, idle = 0, 0, 0
    for i = 0, len(zombies) - 1 do local z = zombies[i]
      if z[ST] == S_CHASE then ch = ch + 1 if dist2d(px, pz, z[ZX], z[ZZ]) > 30 then far = far + 1 end end
      if z[ST] == S_IDLE then idle = idle + 1 end end
    FARCH = (FARCH or 0) + far; CHS = (CHS or 0) + ch; IDL = (IDL or 0) + idle; SAMP = (SAMP or 0) + 1
  end
  if ai_phase then phases[ai_phase] = (phases[ai_phase] or 0) + 1 end
  if app == APP_TITLE and n > 200 then break end
end
local t = {} for k, v in pairs(seen) do t[#t + 1] = k .. '=' .. v end table.sort(t)
lua_print(('mode %d done after %d frames: %s | radio %s relays %s glass %s'):format(MODE, n, table.concat(t, ' '), tostring(radio_called), tostring(relays_done), tostring(glass_broken)))
local c = {} for k, v in pairs(CNT) do c[#c + 1] = k .. '=' .. v end lua_print(('avg per sample: chasing %.1f, chasing >30m %.2f, idle %.1f'):format((CHS or 0)/(SAMP or 1), (FARCH or 0)/(SAMP or 1), (IDL or 0)/(SAMP or 1)))
lua_print('early juggernauts: ' .. EARLYJUGG) lua_print('counts: ' .. table.concat(c, ' ') .. ' fires ' .. tostring(fires and len(fires)) .. ' biledN ' .. (function() local n = 0 for _ in pairs(biled or {}) do n = n + 1 end return n end)())
undefined.easy_mode = nil
local u = {} for k, v in pairs(undefined) do u[#u + 1] = k .. ' @ ' .. tostring(v) end table.sort(u)
if #u > 0 then lua_print('undefined globals read:\n  ' .. table.concat(u, '\n  ')) end
