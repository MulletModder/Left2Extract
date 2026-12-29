-- LEFT2EXTRACT - co-op for up to 4 Carriers over local wireless or Wi-Fi / internet.
--
-- The host runs the whole game. Guests send their buttons 30 times a second and get a picture of
-- the world back 20 times a second; they only move their own Carrier ahead of the answer.
-- Every other Carrier (guest or bot) is an entry in `bots`, so the infected, the radar and the
-- drawing code treat them alike. Each one also has a context: the globals player.lua works on
-- (px, hp, mag, ...). switch() swaps those in, the stock single-player code runs, and they are
-- swapped out again.

COOP_PROTO = 1
APP_COOP = 10
local G = _G
local pack, unpack_ = string.pack, string.unpack
local floor = math.floor

coop_on = false             -- in a lobby or a co-op match
coop_role = 0               -- 1 host, 2 guest
coop_match = 0              -- goes up every time the host deploys
coop_phase = 0              -- 0 lobby, 1 loading, 2 playing, 3 leaving
down_state = 0              -- 0 standing, 1 down (can be revived), 2 dead (rejoins later)
down_t = 0
rev_t = 0
my_kills = 0
up_weapon = -1
tracking = false
prompt = ""
interact_need = 150

BLEED_TIME = 1800           -- 30 s to reach a downed Carrier
REJOIN_TIME = 2700          -- 45 s after that he is back, next to a teammate
REVIVE_TIME = 180
local SEND_EVERY = 3
local TIMEOUT, TIMEOUT_LOAD = 480, 1500

SLOT_COL = {[0] = 0x7FE0FF, 0x80FF90, 0xFFD040, 0xFF80C0}
local my_slot = 0
local names = {[0] = "PLAYER", "BOT", "BOT", "BOT"}
local my_name = "PLAYER"
local tick = 0

-- ==========================================================================================
-- CARRIER CONTEXTS
-- ==========================================================================================
local LIGHT = {"px", "py", "pz", "p_floor", "yaw", "hp", "pinned", "pin_tick", "knock_x", "knock_z",
  "threat_id", "threat_t", "hurt_t", "shake", "down_state", "down_t"}
local REST = {"pvy", "aim_yaw", "weapon", "primary_w", "secondary_w", "mag", "reserve", "swing_t", "swing_dir", "lock_id",
  "have_medkit", "have_adren", "heal_t", "adren_t", "fire_cd", "reload_t", "shove_cd", "shove_anim", "muzzle_t", "run_t",
  "moving", "firing", "tracer_t", "tracer", "tracer_y", "throwable", "fire_rounds", "interact_t", "interact_need", "prompt",
  "cst_hold", "rev_t", "my_kills", "up_weapon", "tracking"}
local CTX = {[-1] = {}}
local cur = -1              -- whose position/health is in the globals (-1 the host, else an index into bots)
local cur_full = -1         -- whose weapons and timers are
local scope_own = false     -- true while one Carrier's own actions run (sounds and messages stay with him)
local no_hazard = false

local function swap(list, a, b)
  for n = 1, #list do
    local k = list[n]
    a[k] = G[k]
    G[k] = b[k]
  end
end
local function switch(w)
  if w == cur then return end
  swap(LIGHT, CTX[cur], CTX[w])
  cur = w
end
local function switch_full(w)
  switch(w)
  if w ~= cur_full then
    swap(REST, CTX[cur_full], CTX[w])
    cur_full = w
  end
end
local function get(w, k) if w == cur then return G[k] end return CTX[w][k] end
local function put(w, k, v) if w == cur then G[k] = v else CTX[w][k] = v end end

local function human(w)
  if w == -1 then return true end
  local p = bots[w] and bots[w].peer
  return p ~= nil and p.match == coop_match
end
local function standing(w) return w < len(bots) and get(w, "down_state") == 0 end
local function name_of(w) return names[w + 1] or "BOT" end
function coop_name(slot) return names[slot] or "BOT" end

-- the standing human everyone rallies on: the host while he's up, else the first guest who is
local function leader()
  for w = -1, len(bots) - 1 do if human(w) and standing(w) then return w end end
  return -1
end
local function anchor()
  local t, n = {}, 0
  for w = -1, len(bots) - 1 do if human(w) and standing(w) then n = n + 1 t[n] = w end end
  if n == 0 then return -1 end
  return t[1 + floor(frame / 600) % n]
end

local nearest_human_raw = nearest_human
function nearest_human(z)
  if not (coop_on and coop_role == 1) or not bots_on then return nearest_human_raw(z) end
  local bx, by, bz, bd = px, py, pz, 1e9
  for w = -1, len(bots) - 1 do
    if human(w) and standing(w) then
      local x, y, zz = get(w, "px"), get(w, "py"), get(w, "pz")
      local d = dist2d(x, zz, z[ZX], z[ZZ]) + abs(y - z[ZY]) * 4
      if d < bd then bx, by, bz, bd = x, y, zz, d end
    end
  end
  return bx, by, bz
end

-- ==========================================================================================
-- INPUT: while `inp` is set the game reads it instead of this console's buttons
-- ==========================================================================================
local inp = nil
local btn_raw, btnp_raw, sx_raw, sy_raw, cx_raw, cy_raw = btn, btnp, stick_x, stick_y, cstick_x, cstick_y
function btn(k) if inp then return inp.held & k ~= 0 end return btn_raw(k) end
function btnp(k) if inp then return inp.edge & k ~= 0 end return btnp_raw(k) end
function stick_x() if inp then return inp.sx end return sx_raw() end
function stick_y() if inp then return inp.sy end return sy_raw() end
function cstick_x() if inp then return inp.cx end return cx_raw() end
function cstick_y() if inp then return inp.cy end return cy_raw() end
local NOTHING = {held = 0, edge = 0, sx = 0, sy = 0, cx = 0, cy = 0}
local KEYS = {KEY_A, KEY_B, KEY_X, KEY_Y, KEY_L, KEY_R, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT}
local DOWN_KEYS = KEY_L | KEY_R | KEY_X
local function read_pad()
  local h, e = 0, 0
  for _, k in ipairs(KEYS) do
    if btn_raw(k) then h = h | k end
    if btnp_raw(k) then e = e | k end
  end
  return {held = h, edge = e, sx = sx_raw(), sy = sy_raw(), cx = cx_raw(), cy = cy_raw()}
end

-- ==========================================================================================
-- PEERS (host side) and the reliable event stream (sounds, messages)
-- ==========================================================================================
local peers = {}            -- id -> peer
local order = {}            -- peers in the order they joined
local function clean(s, n)  -- text from the network: printable ASCII only
  return (tostring(s):gsub("[^\32-\126]", "?"):sub(1, n))
end
local function sdiff(a, b) local d = (a - b) & 0xFFFF if d > 32767 then d = d - 65536 end return d end

local EV_SFX, EV_SAY = 1, 2
local function push_event(p, data, droppable)
  p.evseq = (p.evseq + 1) & 0xFFFF
  local q = p.ev
  if #q >= 40 then
    local at = 1
    for i = 1, #q do if q[i].drop then at = i break end end
    table.remove(q, at)
  end
  q[#q + 1] = {seq = p.evseq, data = data, drop = droppable}
end
local SOUNDS = {"rifle.wav", "shotgun.wav", "smg.wav", "pistol.wav", "revolver.wav", "clang.wav", "punch.wav", "slash.wav", "chop.wav",
  "adren.wav", "alarm.wav", "back.wav", "bandage.wav", "beep.wav", "boom.wav", "burst.wav", "crash.wav", "engine.wav", "groan1.wav",
  "groan2.wav", "hurt.wav", "ignite.wav", "inject.wav", "jar.wav", "leaper.wav", "menu.wav", "objective.wav", "pickup.wav", "radio.wav",
  "relay.wav", "reload.wav", "roar.wav", "rotor.wav", "scream.wav", "shove.wav", "skid.wav", "slam.wav", "swoosh.wav", "throw.wav", "thunder.wav"}
local SOUND_ID = {}
for i, s in ipairs(SOUNDS) do SOUND_ID[s] = i end
local OWN_SOUND = {["hurt.wav"] = true, ["pickup.wav"] = true, ["reload.wav"] = true, ["bandage.wav"] = true, ["inject.wav"] = true, ["menu.wav"] = true}

local function hosting() return coop_on and coop_role == 1 and app == APP_PLAY and coop_phase >= 2 end
local sfx_frame, sfx_seen = -1, {}
local function hears(w, name, own)
  if w == cur then return true end
  if OWN_SOUND[name] and (own or name == "hurt.wav") then return false end
  if not own then return true end
  return dist2d(px, pz, get(w, "px"), get(w, "pz")) < 18
end
local sfx_raw = sfx
function sfx(name)
  if not hosting() then sfx_raw(name) return end
  if sfx_frame ~= frame then sfx_frame = frame sfx_seen = {} end
  local key = name .. cur
  if sfx_seen[key] then return end
  sfx_seen[key] = true
  if hears(-1, name, scope_own) then sfx_raw(name) end
  local id = SOUND_ID[name]
  if not id then return end
  for i = 0, len(bots) - 1 do
    if human(i) and hears(i, name, scope_own) then push_event(bots[i].peer, pack("BB", EV_SFX, id), true) end
  end
end
local say_raw = say
local function say_to(w, text)
  if w == -1 then say_raw(text)
  elseif human(w) then push_event(bots[w].peer, pack("Bs1", EV_SAY, text:sub(1, 60))) end
end
function say(text)
  if not hosting() then say_raw(text) return end
  if scope_own or text:sub(1, 6) == "PINNED" then say_to(cur, text) return end
  for w = -1, len(bots) - 1 do say_to(w, text) end
end

-- ==========================================================================================
-- DAMAGE, GOING DOWN, REVIVING
-- ==========================================================================================
local function say_all(text) local o = scope_own scope_own = false say(text) scope_own = o end
local function go_down()
  hp = 0
  down_state = 1
  down_t = BLEED_TIME
  pinned = false
  knock_x = 0
  knock_z = 0
  say_all(name_of(cur) .. " IS DOWN!")
end
local damage_player_raw = damage_player
function damage_player(amount)
  if not hosting() then damage_player_raw(amount) return end
  if no_hazard or game_state ~= 0 or down_state ~= 0 then return end
  if easy_mode then amount = amount * 0.5 end
  if not human(cur) then amount = amount * 0.8 end
  hp = hp - amount
  hurt_t = 12
  shake = max(shake, 6)
  if frame % 3 == 0 then sfx("hurt.wav") end
  if hp <= 0 then go_down() end
end
local function hurt_who(w, amount)
  local prev, nh = cur, no_hazard
  no_hazard = false
  switch(w)
  damage_player(amount)
  switch(prev)
  no_hazard = nh
end
local function from_bot(i)          -- a bot's record -> its context
  local b, c = bots[i], CTX[i]
  c.px, c.py, c.pz, c.yaw, c.hp = b[B_X], b[B_Y], b[B_Z], b[B_YAW], b[B_HP]
  c.p_floor = floor_of(c.py)
end
local function to_bot(i)            -- a context -> the record everyone draws and targets
  local b, c = bots[i], CTX[i]
  b[B_HP] = c.hp
  b[B_ALIVE] = b2i(c.down_state == 0)
  b[B_PIN] = b2i(c.pinned)
  b.down = c.down_state
end
local bot_damage_raw = bot_damage
function bot_damage(i, amount)
  if not hosting() then bot_damage_raw(i, amount) return end
  hurt_who(i, amount)
  if not human(i) then to_bot(i) end
end
local bot_area_raw = bot_area_damage
function bot_area_damage(x, y, z, r, amount)
  if not hosting() then bot_area_raw(x, y, z, r, amount) return end
  for w = -1, len(bots) - 1 do
    if standing(w) and dist2d(get(w, "px"), get(w, "pz"), x, z) < r and abs(get(w, "py") - y) < 1.6 then hurt_who(w, amount) end
  end
end
local bloater_burst_raw = bloater_burst
function bloater_burst(x, y, z)
  if not hosting() then bloater_burst_raw(x, y, z) return end
  local nh = no_hazard
  no_hazard = true                  -- the area pass below covers everyone once
  bloater_burst_raw(x, y, z)
  no_hazard = nh
end
local pipe_explode_raw = pipe_explode
function pipe_explode(x, y, z)
  if hosting() then bot_area_damage(x, y, z, 3.5, 30) end
  pipe_explode_raw(x, y, z)
end
-- acid and fire on the ground hurt whoever stands in them
local function hazards()
  if frame % 20 ~= 0 then return end
  for w = -1, len(bots) - 1 do
    if standing(w) then
      local x, y, z = get(w, "px"), get(w, "py"), get(w, "pz")
      for i = 0, len(acid) - 1 do
        local a = acid[i]
        if dist2d(x, z, a[0], a[1]) < 2.4 and abs(y - a[3]) < 1.6 then hurt_who(w, 4) end
      end
      for i = 0, len(fires) - 1 do
        local f, r = fires[i], 2.4
        if f[3] < 90 then r = 1.6 end
        if dist2d(x, z, f[0], f[2]) < r and abs(y - f[1]) < 1.5 then hurt_who(w, 4) end
      end
    end
  end
end

-- a Leaper that dies or is shoved lets go of the Carrier it was on, whoever did it
local kill_zombie_raw = kill_zombie
function kill_zombie(z)
  if hosting() and z[ST] == S_PIN then
    if z[TG] < len(bots) then put(z[TG], "pinned", false) end
    z[ST] = S_CHASE
  end
  kill_zombie_raw(z)
end
local shove_free_raw = bot_shove_free
function bot_shove_free()
  if not hosting() then shove_free_raw() return end
  for i = 0, len(zombies) - 1 do
    local z = zombies[i]
    if z[ST] == S_PIN and z[TG] < len(bots) and (z[TG] == cur or dist2d(px, pz, z[ZX], z[ZZ]) < 2.3) then
      put(z[TG], "pinned", false)
      z[ST] = S_STAGGER
      z[TM] = 80
      z[CD] = 240
      z[VX] = sin(yaw) * 0.28
      z[VZ] = cos(yaw) * 0.28
      if z[TG] == cur then say("Shook it off!") else
        say("Got it off " .. name_of(z[TG]) .. "!")
        say_to(z[TG], name_of(cur) .. " GOT IT OFF YOU")
      end
    end
  end
end

local function stand_up(w, health)
  put(w, "down_state", 0)
  put(w, "down_t", 0)
  put(w, "hp", health)
  put(w, "pinned", false)
  if w >= 0 then to_bot(w) end
end
-- hold A next to a downed teammate. Returns true while one is in reach
local function update_revive()
  local best, bd = nil, 1.9
  for w = -1, len(bots) - 1 do
    if w ~= cur and get(w, "down_state") == 1 and abs(get(w, "py") - py) < 1.5 then
      local d = dist2d(px, pz, get(w, "px"), get(w, "pz"))
      if d < bd then best, bd = w, d end
    end
  end
  if not best then rev_t = 0 return false end
  prompt = "Hold A: revive " .. name_of(best)
  interact_need = REVIVE_TIME
  if btn(KEY_A) then
    rev_t = rev_t + 1
    if adren_t > 0 then rev_t = rev_t + 1 end
    if rev_t % 40 == 1 then sfx("bandage.wav") end
    if rev_t >= REVIVE_TIME then
      stand_up(best, 40)
      rev_t = 0
      sfx("objective.wav")
      say_all(name_of(cur) .. " REVIVED " .. name_of(best))
    end
  else rev_t = 0 end
  interact_t = rev_t
  return true
end
-- bleeding out, then a wait, then back in beside a teammate
local function tick_down(w)
  if get(w, "down_state") == 0 then return end
  local t = get(w, "down_t") - 1
  put(w, "down_t", t)
  local l = leader()
  if get(w, "down_state") == 2 and l ~= w then
    -- watch a teammate meanwhile
    for _, k in ipairs{"px", "py", "pz", "p_floor"} do put(w, k, get(l, k)) end
  end
  if t > 0 then return end
  if get(w, "down_state") == 1 then
    put(w, "down_state", 2)
    put(w, "down_t", REJOIN_TIME)
    say_all(name_of(w) .. " IS DEAD")
  else
    stand_up(w, 50)
    say_all(name_of(w) .. " IS BACK")
  end
  if w >= 0 then
    if not human(w) then bots[w][B_X], bots[w][B_Y], bots[w][B_Z] = CTX[w].px, CTX[w].py, CTX[w].pz end
    to_bot(w)
  end
end

-- ==========================================================================================
-- THE SQUAD
-- ==========================================================================================
local function fresh_context(p, s)
  -- let the stock reset fill a full set of player globals, then keep a copy
  local keep = {}
  for _, l in ipairs{LIGHT, REST} do for _, k in ipairs(l) do keep[k] = G[k] end end
  primary_w, secondary_w = p, s
  reset_player()
  throwable, fire_rounds, interact_t, interact_need, prompt, cst_hold, shake = 0, 0, 0, 150, "", 0, 0
  down_state, down_t, rev_t, my_kills, up_weapon, tracking = 0, 0, 0, 0, -1, false
  local c = {}
  for _, l in ipairs{LIGHT, REST} do for _, k in ipairs(l) do c[k] = G[k] end end
  for k, v in pairs(keep) do G[k] = v end
  return c
end
local function add_entry(peer)
  local i = len(bots)
  local a = start_yaw + 150 + i * 30
  local x, z = px + sin(a) * 1.6, pz + cos(a) * 1.6
  if not open_ground(x, py, z) then x, z = px, pz end
  local w = (primary_w + 1 + i) % 3
  add(bots, L{x, py, z, start_yaw, w, 100, 1, 0, 0, 0, irnd(0, 20), 0, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, i + 1, 0})
  local c = fresh_context(peer and peer.p or w, peer and peer.s or 3)
  c.px, c.py, c.pz = x, py, z
  CTX[i] = c
  bots[i].peer = peer
  to_bot(i)
  if peer then peer.slot = i end
  return i
end
local function name_squad()
  names = {[0] = my_name, "BOT", "BOT", "BOT"}
  for i = 0, len(bots) - 1 do
    names[i + 1] = bots[i].peer and bots[i].peer.name or ("BOT-" .. (i + 2))
  end
end
local reset_bots_raw = reset_bots
function reset_bots()
  if not coop_on then reset_bots_raw() return end
  cur, cur_full = -1, -1
  CTX = {[-1] = {}}
  bots = L{}
  bot_tgt = -1
  down_state, down_t, rev_t, my_kills, up_weapon, tracking, shake = 0, 0, 0, 0, -1, false, 0
  interact_need, cst_hold = 150, 0
  if coop_role == 1 then
    for _, p in ipairs(order) do add_entry(p) end
    while len(bots) < min(3, #order + bot_count) do add_entry(nil) end
    name_squad()
  end
  bots_on = len(bots) > 0
end
-- someone joined mid-match: he takes over a bot if there is one
local function seat(p)
  for i = 0, len(bots) - 1 do
    if not bots[i].peer then
      bots[i].peer = p
      p.slot = i
      from_bot(i)
      local c, n = CTX[i], fresh_context(p.p, p.s)
      for _, k in ipairs(REST) do c[k] = n[k] end
      c.aim_yaw = c.yaw
      name_squad()
      return
    end
  end
  if len(bots) < 3 then
    switch(leader())
    add_entry(p)
    switch(-1)
    bots_on = true
    name_squad()
  end
end
local function drop_peer(p, why)
  peers[p.id] = nil
  for i, q in ipairs(order) do if q == p then table.remove(order, i) break end end
  if app ~= APP_COOP and p.slot and bots[p.slot] and bots[p.slot].peer == p then
    local i, b, c = p.slot, bots[p.slot], CTX[p.slot]
    b.peer = nil
    b[B_X], b[B_Y], b[B_Z], b[B_YAW], b[B_W], b[B_HP] = c.px, c.py, c.pz, c.yaw, c.primary_w, c.hp
    b[B_VY], b[B_MV], b[B_HEAL], b[B_TT], b[B_TGT] = 0, 0, 0, 0, -1
    b.shove, b.swing, b.adren = false, false, false
    to_bot(i)
    say_all(p.name .. (why or " LEFT") .. " - A BOT TAKES OVER")
    name_squad()
  end
  coop_guests = #order
end

local zombie_think_solo = bot_zombie_think
function bot_zombie_think(nz, ni)
  if not hosting() then zombie_think_solo(nz, ni) return end
  local t = nz[TG]
  if nz[ST] ~= S_PIN and ((frame + nz[ID]) % 15 == 0 or not standing(t)) then
    local bd = 1e9
    for w = -1, len(bots) - 1 do
      if standing(w) then
        local d = dist2d(get(w, "px"), get(w, "pz"), nz[ZX], nz[ZZ]) + abs(get(w, "py") - nz[ZY]) * 4
        if not human(w) then d = d + 1.5 end
        if d < bd then t, bd = w, d end
      end
    end
    if t >= len(bots) then t = -1 end
    nz[TG] = t
  end
  switch(t)                 -- left in place: the next one often hunts the same Carrier, host_update restores
  zombie_think(nz, ni)
end

-- bots stick with the leader, but go to anyone who is down and help him up
local update_one_bot_raw = update_one_bot
function update_one_bot(b, i)
  if not hosting() then update_one_bot_raw(b, i) return end
  if human(i) then return end
  local to, bd = leader(), 14
  for w = -1, len(bots) - 1 do
    if w ~= i and get(w, "down_state") == 1 then
      local d = dist2d(get(w, "px"), get(w, "pz"), b[B_X], b[B_Z]) + abs(get(w, "py") - b[B_Y]) * 4
      if d < bd then to, bd = w, d end
    end
  end
  local prev = cur
  switch(to)
  update_one_bot_raw(b, i)
  local helping = down_state == 1 and bd < 3.4 and b[B_PIN] == 0
  switch(prev)
  if helping then
    b.rev = (b.rev or 0) + 1
    if b.rev >= REVIVE_TIME * 1.5 then
      b.rev = 0
      stand_up(to, 40)
      say_all(name_of(i) .. " REVIVED " .. name_of(to))
    end
  else b.rev = 0 end
end

-- ==========================================================================================
-- HOST: one frame of the game
-- ==========================================================================================
local last_pad = NOTHING
local function carrier_tick(w, input)
  switch_full(w)
  scope_own = true
  if down_state == 2 then prompt = "" scope_own = false return end
  if down_state == 1 then
    -- on the floor: turn and fire a pistol, nothing else
    input = {held = input.held & DOWN_KEYS, edge = input.edge & DOWN_KEYS, sx = 0, sy = 0, cx = input.cx, cy = input.cy}
    if up_weapon < 0 then
      up_weapon = weapon
      weapon = 3
      mag[3] = W_MAG[3]
      reload_t, heal_t, fire_cd = 0, 0, 0
    end
  elseif up_weapon >= 0 then
    weapon = up_weapon
    up_weapon = -1
    reload_t = 0
  end
  inp = input
  local k0 = kills
  p_t = -1
  update_player()
  tracking = p_t >= 0
  if py < -6 or abs(px) > map_hx + 12 or abs(pz) > map_hz + 40 then      -- knocked out of the map
    px, py, pz, pvy, knock_x, knock_z = start_x, start_y, start_z, 0, 0, 0
  end
  if down_state == 0 then
    if update_revive() then
      -- helping a teammate up comes before anything else A does
    elseif game_mode == 0 then
      prompt = ""
      scope_own = false
      update_objectives()
      scope_own = true
    else prompt = "" end
    if rev_t == 0 then update_throwable_pickups() end
    if btnp(KEY_RIGHT) and not pinned and heal_t == 0 then throw_item() end
  else
    prompt = ""
    interact_t = 0
  end
  my_kills = my_kills + kills - k0
  inp = nil
  scope_own = false
end
local function show_entry(i)        -- a guest's context -> what others see of him
  local b, c = bots[i], CTX[i]
  b[B_X], b[B_Y], b[B_Z], b[B_YAW], b[B_W] = c.px, c.py, c.pz, c.yaw, c.weapon
  b[B_MV], b[B_RUN], b[B_TT], b[B_HEAL] = b2i(c.moving), c.run_t, c.tracer_t, c.heal_t
  local t = c.tracer
  b[B_AX], b[B_AZ], b[B_BX], b[B_BZ], b[B_AY] = t[0], t[1], t[2], t[3], c.tracer_y
  b.shove, b.swing, b.swdir, b.adren = c.shove_anim > 0, c.swing_t > 0 and c.swing_t, c.swing_dir, c.adren_t > 0
  to_bot(i)
end

-- the next buttons of a guest. Lost packets are covered because each carries the last few frames
local function next_input(p)
  local a = table.remove(p.q, 1)
  if not a then return {held = p.held, edge = 0, sx = p.lsx or 0, sy = p.lsy or 0, cx = p.lcx or 0, cy = p.lcy or 0} end
  local e = a.held & ~p.held
  p.held = a.held
  p.ack = a.seq
  if #p.q > 6 then
    a = table.remove(p.q, 1)
    e = e | (a.held & ~p.held)
    p.held = a.held
    p.ack = a.seq
  end
  p.lsx, p.lsy, p.lcx, p.lcy = a.sx, a.sy, a.cx, a.cy
  return {held = a.held, edge = e, sx = a.sx, sy = a.sy, cx = a.cx, cy = a.cy}
end

local start_outro_raw = start_outro
local boarding = false
function start_outro()
  if hosting() and not boarding then return end     -- coop_board decides
  start_outro_raw()
end
local waiting_board = false
local function coop_board()
  waiting_board = false
  local x, z
  if campaign == 1 and hum_state == 3 then x, z = hum_x, hum_z - 2.9
  elseif campaign == 0 and heli_state == 2 then x, z = LZ_X, LZ_Z
  else return end
  local up, near = 0, 0
  for w = -1, len(bots) - 1 do
    if human(w) and standing(w) then
      up = up + 1
      if dist2d(get(w, "px"), get(w, "pz"), x, z) < 4.6 and abs(get(w, "py")) < 2 and not get(w, "pinned") then near = near + 1 end
    end
  end
  if up > 0 and near == up then
    boarding = true
    start_outro()
    boarding = false
    coop_phase = 3
  elseif near > 0 then waiting_board = true end
end

local menu_open = false
local function host_update()
  if game_state == 1 then
    frame = frame + 1
    update_storm()
    update_ekg()
    if message_t > 0 then message_t = message_t - 1 end
    if btnp(KEY_A) or btnp(KEY_START) then enter_credits() return end
    update_outro()
    update_infected()
    update_camera()
    return
  end
  if game_state == 2 then
    if btnp(KEY_A) and dead_t > 70 then start_mission() return end
    if btnp(KEY_START) then enter_title() return end
  else
    if btnp(KEY_START) then menu_open = not menu_open end
    if menu_open and btnp(KEY_SELECT) then menu_open = false enter_title() return end
  end
  frame = frame + 1
  update_storm()
  update_ekg()
  if message_t > 0 then message_t = message_t - 1 end
  if game_state == 0 then
    mission_t = mission_t + 1
    local pad = read_pad()
    if menu_open then pad = NOTHING end
    for w = -1, len(bots) - 1 do tick_down(w) end
    carrier_tick(-1, pad)
    for i = 0, len(bots) - 1 do
      if human(i) then
        carrier_tick(i, next_input(bots[i].peer))
      end
    end
    switch_full(-1)
    for i = 0, len(bots) - 1 do
      if human(i) then show_entry(i) else to_bot(i) end
    end
    update_bots()
    for i = 0, len(bots) - 1 do if not human(i) and CTX[i].down_state == 0 then from_bot(i) end end
  else dead_t = dead_t + 1 end
  for i = 0, len(bots) - 1 do if CTX[i].shake > 0 then CTX[i].shake = CTX[i].shake - 0.5 end end
  if shake > 0 then shake = shake - 0.5 end

  -- the world, seen from a different standing Carrier every ten seconds
  local a = anchor()
  if a ~= ai_anchor then ai_anchor = a ai_hp = get(a, "hp") end
  switch(a)
  local s0 = 0
  for w = -1, len(bots) - 1 do s0 = max(s0, get(w, "shake")) end
  update_infected()
  switch(a)
  if game_state == 0 then
    no_hazard = true
    update_acid()
    inp = NOTHING                 -- throwing was handled per Carrier
    update_throwables()
    inp = nil
    no_hazard = false
    hazards()
    if hum_state == 1 or hum_state == 2 then      -- the humvee checks one Carrier, this the others
      for w = -1, len(bots) - 1 do
        if w ~= cur and standing(w) and get(w, "hurt_t") == 0 and abs(get(w, "py")) < 1.5 and dist2d(get(w, "px"), get(w, "pz"), hum_x, hum_z) < 2.4 then
          hurt_who(w, 25)
          put(w, "knock_x", (get(w, "px") - hum_x) * 0.3)
          put(w, "knock_z", -0.5)
        end
      end
    end
    update_alarms()
    update_director()
  end
  local s1 = 0
  for w = -1, len(bots) - 1 do s1 = max(s1, get(w, "shake")) end
  switch(-1)
  -- an explosion or a Juggernaut shakes everyone; one Carrier's bruise (6) doesn't
  if s1 > s0 and s1 > 7 then for w = -1, len(bots) - 1 do put(w, "shake", max(get(w, "shake"), s1)) end end
  for i = 0, len(bots) - 1 do to_bot(i) end
  if game_state == 0 then
    coop_board()
    local any = false
    for w = -1, len(bots) - 1 do if human(w) and standing(w) then any = true end end
    if not any and game_state == 0 then
      game_state = 2
      dead_t = 0
      if game_mode == 1 then end_survival() else say("Your squad was overrun.") end
    end
  end
  update_camera()
end

-- ==========================================================================================
-- SNAPSHOTS: the host packs the world once, then adds each guest's private half
-- ==========================================================================================
local function i2(v) return floor(clamp(v, -32000, 32000)) end
local function pos(v) return i2(v * 400 + 0.5) end
local function u1(v) return floor(clamp(v, 0, 255)) end
local function u2(v) return floor(clamp(v, 0, 65535)) end
local function ang(v) return floor(v * 256 / 360 + 0.5) & 255 end
local function bit(c, b) if c then return b end return 0 end
local function bits(list, f)
  local m = 0
  for i = 0, min(15, len(list) - 1) do if f(list[i]) then m = m | (1 << i) end end
  return m
end
local function avail(p) return p[2] == 1 end

local function pack_carrier(slot, x, y, z, yw, h, w, kl, flags, t, ty)
  local s = pack("<BI2i2i2i2BBBBI2", slot, flags, pos(x), pos(y), pos(z), ang(yw), u1(h), w, 0, u2(kl))
  if flags & 64 ~= 0 then s = s .. pack("<i2i2i2i2i2", pos(t[0]), pos(t[1]), pos(t[2]), pos(t[3]), pos(ty)) end
  return s
end
local function pack_world()
  local o = {}
  local f = bit(power_on, 1) | bit(have_case, 2) | bit(radio_called, 4) | bit(glass_broken, 8) | bit(waiting_board, 16)
  o[1] = pack("<BBI2I4I4I4Bi2", game_state, f, u2(kills), mission_t, surv_t, max(0, floor(finale_t)), surv_medal, u2(dead_t))
  o[2] = pack("<BBBi2i2BBBi2", relays_done, bits(relays, function(r) return r[3] == 1 end), hum_state, pos(hum_x), pos(hum_z), ang(hum_yaw),
    heli_state, ai_phase or 3, pos(heli_y))
  o[3] = pack("<I2I2I2I2I2I2I2I2I2B", bits(medkits, avail), bits(adren_pickups, avail), bits(ammo_crates, function(c) return c[2] <= 0 end),
    bits(pipe_pickups, avail), bits(bile_pickups, avail), bits(fire_pickups, avail), bits(molo_pickups, avail),
    len(car_alarm) > 0 and (function() local m = 0 for i = 0, len(car_alarm) - 1 do if car_alarm[i] > 0 then m = m | (1 << i) end end return m end)() or 0,
    u2(lure_t), lure_kind) .. pack("<i2i2i2B", pos(lure_x), pos(lure_y), pos(lure_z), u1(stress * 255))
  -- things in flight or on the ground
  local function list(l, most, fn)
    local n = min(len(l), most)
    local t = {pack("B", n)}
    for i = len(l) - n, len(l) - 1 do t[#t + 1] = fn(l[i]) end
    o[#o + 1] = table.concat(t)
  end
  list(proj, 5, function(p) return pack("<BBi2i2i2", p[0], p[7], pos(p[1]), pos(p[2]), pos(p[3])) end)
  list(acid, 6, function(a) return pack("<i2i2i2I2", pos(a[0]), pos(a[1]), pos(a[3]), u2(a[2])) end)
  list(fires, 5, function(a) return pack("<i2i2i2I2", pos(a[0]), pos(a[1]), pos(a[2]), u2(a[3])) end)
  list(bile_splats, 4, function(a) return pack("<i2i2i2I2", pos(a[0]), pos(a[1]), pos(a[3]), u2(a[2])) end)
  list(rings, 4, function(a) return pack("<i2i2i2B", pos(a[0]), pos(a[1]), pos(a[3]), u1(a[2])) end)
  -- the squad
  o[#o + 1] = pack("B", 1 + len(bots))
  o[#o + 1] = pack_carrier(0, px, py, pz, yaw, hp, weapon, my_kills, bit(moving, 1) | bit(pinned, 2) | bit(heal_t > 0, 4) | bit(shove_anim > 0, 8)
    | bit(down_state == 1, 16) | bit(down_state == 2, 32) | bit(tracer_t > 0, 64) | 128 | bit(adren_t > 0, 256) | bit(swing_t > 0, 512) | bit(swing_dir > 0, 1024), tracer, tracer_y)
  for i = 0, len(bots) - 1 do
    local b, c = bots[i], CTX[i]
    o[#o + 1] = pack_carrier(i + 1, b[B_X], b[B_Y], b[B_Z], b[B_YAW], b[B_HP], b[B_W], c.my_kills, bit(b[B_MV] == 1, 1) | bit(b[B_PIN] == 1, 2) | bit(b[B_HEAL] > 0, 4) | bit(b.shove, 8)
      | bit(c.down_state == 1, 16) | bit(c.down_state == 2, 32) | bit(b[B_TT] > 0, 64) | bit(human(i), 128) | bit(b.adren, 256) | bit(b.swing, 512) | bit((b.swdir or 1) > 0, 1024),
      {[0] = b[B_AX], b[B_AZ], b[B_BX], b[B_BZ]}, b[B_AY])
  end
  return table.concat(o)
end
local function pack_infected()
  local t = {}
  for i = 0, len(zombies) - 1 do
    local z = zombies[i]
    local k = 0
    if z[ZT] == T_JUGGERNAUT then k = u1(z[HP] * 255 / (zmax[z[ID]] or Z_HP[T_JUGGERNAUT])) elseif z[ST] == S_CLIMB then k = u1(z[CH] * 50) end
    t[i] = pack("<I2BBi2i2i2BBB", z[ID] & 0xFFFF, z[ZT] | (z[ST] << 4), u1(z[TM]), pos(z[ZX]), pos(z[ZY]), pos(z[ZZ]), ang(z[YW]),
      bit(z[FL] > 0, 1) | bit(z[BURN] > 0, 2) | bit(biled[z[ID]], 4), k)
  end
  return t
end
local function pack_events(p, room)
  local t, n = {}, 0
  for _, e in ipairs(p.ev) do
    if room < #e.data + 2 or n >= 40 then break end
    n = n + 1
    t[n] = pack("<I2", e.seq) .. e.data
    room = room - #t[n]
  end
  return pack("B", n) .. table.concat(t)
end
local ZREC = 13
local function send_snapshots()
  local world, zs
  for i = 0, len(bots) - 1 do
    local p = bots[i].peer
    if p and human(i) then
      world = world or pack_world()
      zs = zs or pack_infected()
      local c = CTX[i]
      local f = bit(c.have_medkit, 1) | bit(c.have_adren, 2) | bit(c.pinned, 4) | bit(c.tracking, 8) | bit(c.tracer_t > 0, 16) | bit(c.firing, 32)
      local own = pack("<BI2i2i2i2i2BBBBBBBB", i + 1, f, pos(c.px), pos(c.py), pos(c.pz), i2(c.yaw * 90), u1(c.hp), c.down_state, c.weapon, c.primary_w, c.secondary_w,
          c.throwable, u1(c.fire_rounds), u1(c.hurt_t))
        .. pack("<I2I2I2I2I2I2I2BBi2", u2(c.down_t), u2(c.heal_t), u2(c.adren_t), u2(c.reload_t), u2(c.interact_t), u2(c.interact_need), u2(c.my_kills), u1(c.muzzle_t), u1(c.shake * 8),
          c.lock_id < 0 and -1 or (c.lock_id & 0x7FFF))
        .. pack("BBBBBBBB", c.mag[0], c.mag[1], c.mag[2], c.mag[3], c.mag[4], u1(c.reserve[0]), u1(c.reserve[1]), u1(c.reserve[2])) .. pack("s1", c.prompt:sub(1, 44))
        .. pack("<i2i2i2i2i2", pos(c.tracer[0]), pos(c.tracer[1]), pos(c.tracer[2]), pos(c.tracer[3]), pos(c.tracer_y))
      local head = pack("<BBI4I2", 83, coop_match, frame, p.ack or 0)      -- 'S'
      local ev = pack_events(p, 260)
      local room = 1390 - #head - #own - #world - #ev - 1
      local zt, n = {}, 0
      for j = 0, len(zombies) - 1 do
        local z = zombies[j]
        if (n + 1) * ZREC <= room and (z[ZT] == T_JUGGERNAUT or dist2d(z[ZX], z[ZZ], c.px, c.pz) < 32) then n = n + 1 zt[n] = zs[j] end
      end
      net_send(p.id, table.concat{head, own, world, pack("B", n), table.concat(zt), ev})
    end
  end
end

-- ==========================================================================================
-- LOBBY PACKETS
-- ==========================================================================================
coop_sel = 0                -- 0-3, as on the title screen
local my_ready = false
local lobby = {}            -- what the players list shows: {name, p, s, ready}
local function advert() return ("%s|%d|%d|%s"):format(my_name, 1 + #order, coop_sel, VERSION) end
local function build_lobby()
  lobby = {{name = my_name, p = primary_w, s = secondary_w, ready = true}}
  for _, p in ipairs(order) do lobby[#lobby + 1] = {name = p.name, p = p.p, s = p.s, ready = p.ready} end
end
local function send_lobby()
  build_lobby()
  for n, p in ipairs(order) do
    local t = {}
    if app == APP_PLAY then
      for i = 0, len(bots) do t[#t + 1] = pack("<s1BBB", names[i], 0, 3, 1) end
    else
      for _, q in ipairs(lobby) do t[#t + 1] = pack("<s1BBB", q.name, q.p, q.s, b2i(q.ready)) end
    end
    net_send(p.id, pack("<BBBBBBBBB", 76, COOP_PROTO, coop_phase, coop_match, coop_sel, bot_count, b2i(easy_mode), n + 1, #t) .. table.concat(t))   -- 'L'
  end
end

local function host_packet(id, d)
  local k = d:byte(1)
  local p = peers[id]
  if k == 72 then                                   -- 'H': hello, protocol, version, name
    local _, proto, ver, name = unpack_("<BBs1s1", d)
    if proto ~= COOP_PROTO or ver ~= VERSION then net_send(id, pack("<Bs1", 88, "HOST HAS VERSION " .. VERSION)) return end
    if not p then
      if #order >= 3 then net_send(id, pack("<Bs1", 88, "THAT GAME IS FULL")) return end
      name = clean(name, 10)
      if name == "" then name = "PLAYER" end
      p = {id = id, name = name, p = 0, s = 3, ready = false, match = -1, last = tick, q = {}, held = 0, ack = 0, ev = {}, evseq = 0}
      peers[id] = p
      order[#order + 1] = p
      coop_guests = #order
      net_advert(advert())
      if app == APP_PLAY and coop_phase == 2 then seat(p) say_all(name .. " JOINED") else sfx_raw("pickup.wav") end
    end
    p.last = tick
    p.ev, p.evseq, p.match, p.lastseq = {}, 0, -1, nil      -- he is starting over
    return
  end
  if not p then return end
  p.last = tick
  if k == 81 then drop_peer(p) net_advert(advert()) return end          -- 'Q'
  if k == 73 then                                   -- 'I': match loaded, kit, ready, event ack, inputs
    local _, match, pw, sw, rd, ack, seq, n, at = unpack_("<BbBBBI2I2B", d)
    if pw > 2 or sw < 3 or sw > 8 or n > 12 then return end
    p.p, p.s, p.ready = pw, sw, rd == 1
    if match == coop_match and p.match ~= match then
      p.match, p.q, p.held, p.lastseq = match, {}, 0, nil
      if p.slot and bots[p.slot] and bots[p.slot].peer == p and app == APP_PLAY then
        -- a bot was covering for him while he loaded
        local c = CTX[p.slot]
        from_bot(p.slot)
        c.primary_w, c.secondary_w, c.weapon, c.aim_yaw = pw, sw, pw, c.yaw
      end
    end
    while p.ev[1] and sdiff(ack, p.ev[1].seq) >= 0 do table.remove(p.ev, 1) end
    for i = 1, n do
      local h, a, b, c, e
      h, a, b, c, e, at = unpack_("<I2bbbb", d, at)
      local s = (seq - n + i) & 0xFFFF
      if match == coop_match and (not p.lastseq or sdiff(s, p.lastseq) > 0) then
        p.lastseq = s
        if #p.q < 30 then p.q[#p.q + 1] = {seq = s, held = h, sx = clamp(a / 127, -1, 1), sy = clamp(b / 127, -1, 1), cx = clamp(c / 127, -1, 1), cy = clamp(e / 127, -1, 1)} end
      end
    end
  end
end

-- ==========================================================================================
-- GUEST
-- ==========================================================================================
local host_last, host_phase, host_match, joined = 0, 0, 0, false
local loaded_match = -1
local evack, seq, sent, hist = 0, 0, {}, {}
local snap_frame = -1
local own = {x = 0, y = 0, z = 0, yaw = 0}
local by_id = {}
coop_error = ""

local function leave(why)
  net_close()
  coop_on, coop_role, joined, coop_guests = false, 0, false, 0
  peers, order, by_id = {}, {}, {}
  coop_error = why or ""
  inp, menu_open = nil, false
  cur, cur_full, scope_own, no_hazard = -1, -1, false, false
  down_state = 0
  easy_mode = nil           -- back to the saved setting
end
local function quit_to_menu(why)
  leave(why)
  enter_title()
  if coop_error ~= "" then coop_open_menu() end
end

local function set_bits(list, m, f) for i = 0, len(list) - 1 do f(list[i], m & (1 << i) ~= 0, i) end end
local function set_avail(p, on) p[2] = b2i(on) end
local function read_snapshot(d)
  local _, match, fr, ack, at = unpack_("<BBI4I2", d)
  if match ~= loaded_match or fr <= snap_frame or app ~= APP_PLAY then return end
  local first = snap_frame < 0
  snap_frame = fr
  -- me
  local slot, f, x, y, z, yw, dn, ht, mz, sh, lk
  local ds0 = down_state
  slot, f, x, y, z, yw, hp, down_state, weapon, primary_w, secondary_w, throwable, fire_rounds, ht, at = unpack_("<BI2i2i2i2i2BBBBBBBB", d, at)
  down_t, heal_t, adren_t, reload_t, interact_t, interact_need, my_kills, mz, sh, lk, at = unpack_("<I2I2I2I2I2I2I2BBi2", d, at)
  my_slot = slot
  hurt_t = max(hurt_t - SEND_EVERY, ht)
  muzzle_t = max(muzzle_t, mz)
  shake = max(shake, sh / 8)
  lock_id = lk
  have_medkit, have_adren, pinned, tracking = f & 1 ~= 0, f & 2 ~= 0, f & 4 ~= 0, f & 8 ~= 0
  mag[0], mag[1], mag[2], mag[3], mag[4], reserve[0], reserve[1], reserve[2], at = unpack_("BBBBBBBB", d, at)
  prompt, at = unpack_("s1", d, at)
  local a, b, c, e, g
  a, b, c, e, g, at = unpack_("<i2i2i2i2i2", d, at)
  if f & 16 ~= 0 then tracer = L{a / 400, b / 400, c / 400, e / 400} tracer_y = g / 400 tracer_t = 4 end
  own.x, own.y, own.z, own.yaw = x / 400, y / 400, z / 400, yw / 90
  -- pull my predicted position toward the host's: compare with where I was when he saw this input
  local h = hist[ack & 63]
  if first or ds0 ~= down_state or not h or h.seq ~= ack then px, py, pz = own.x, own.y, own.z
    hist = {}
  else
    local ex, ey, ez = own.x - h.x, own.y - h.y, own.z - h.z
    local k = 0.25
    if abs(ex) + abs(ez) > 2 or abs(ey) > 1.2 then k = 1 end
    ex, ey, ez = ex * k, ey * k, ez * k
    px, py, pz = px + ex, py + ey, pz + ez
    for _, q in pairs(hist) do q.x, q.y, q.z = q.x + ex, q.y + ey, q.z + ez end
  end
  -- the mission
  local gs, wf, stage, m, rl, ph, hy, st, lt
  local gs0, glass0, hum0 = game_state, glass_broken, hum_state
  gs, wf, kills, mission_t, surv_t, finale_t, surv_medal, g, at = unpack_("<BBI2I4I4I4Bi2", d, at)
  power_on, have_case, radio_called, glass_broken, waiting_board = wf & 1 ~= 0, wf & 2 ~= 0, wf & 4 ~= 0, wf & 8 ~= 0, wf & 16 ~= 0
  relays_done, rl, hum_state, a, b, c, heli_state, ph, hy, at = unpack_("<BBBi2i2BBBi2", d, at)
  hum_x, hum_z, hum_yaw, heli_y = a / 400, b / 400, c * 360 / 256, hy / 400
  ai_phase = ph
  set_bits(relays, rl, function(r, on) r[3] = b2i(on) end)
  local m1, m2, m3, m4, m5, m6, m7, m8
  m1, m2, m3, m4, m5, m6, m7, m8, lt, lure_kind, at = unpack_("<I2I2I2I2I2I2I2I2I2B", d, at)
  a, b, c, st, at = unpack_("<i2i2i2B", d, at)
  lure_t, lure_x, lure_y, lure_z, stress = lt, a / 400, b / 400, c / 400, st / 255
  intensity = stress
  set_bits(medkits, m1, set_avail)
  set_bits(adren_pickups, m2, set_avail)
  set_bits(ammo_crates, m3, function(p, on) p[2] = 1 - b2i(on) end)
  set_bits(pipe_pickups, m4, set_avail)
  set_bits(bile_pickups, m5, set_avail)
  set_bits(fire_pickups, m6, set_avail)
  set_bits(molo_pickups, m7, set_avail)
  for i = 0, len(car_alarm) - 1 do car_alarm[i] = m8 >> i & 1 end
  if glass_broken and not glass0 then break_glass() end
  -- lists
  local function list(fn)
    local n
    n, at = unpack_("B", d, at)
    local l = L{}
    for i = 1, n do add(l, fn()) end
    return l
  end
  local spin = frame * 23
  proj = list(function() local k, s, i, j, q k, s, i, j, q, at = unpack_("<BBi2i2i2", d, at) return L{k, i / 400, j / 400, q / 400, 0, 0, 0, s, 0, spin} end)
  local function four() local i, j, q, t i, j, q, t, at = unpack_("<i2i2i2I2", d, at) return i / 400, j / 400, q / 400, t end
  acid = list(function() local i, j, q, t = four() return L{i, j, t, q} end)
  fires = list(function() return L{four()} end)
  bile_splats = list(function() local i, j, q, t = four() return L{i, j, t, q} end)
  rings = list(function() local i, j, q, t i, j, q, t, at = unpack_("<i2i2i2B", d, at) return L{i / 400, j / 400, t, q / 400} end)
  -- the squad: everyone but me goes in bots, in slot order
  local n, k
  n, at = unpack_("B", d, at)
  k = 0
  for i = 1, n do
    local s, fl, bx, by, bz, by2, bh, bw, _r, bk
    s, fl, bx, by, bz, by2, bh, bw, _r, bk, at = unpack_("<BI2i2i2i2BBBBI2", d, at)
    local t0, t1, t2, t3, t4
    if fl & 64 ~= 0 then t0, t1, t2, t3, t4, at = unpack_("<i2i2i2i2i2", d, at) end
    if s ~= my_slot then
      local v = bots[k]
      if not v or v[B_SLOT] ~= s then
        v = L{bx / 400, by / 400, bz / 400, 0, bw, bh, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, s, 0}
        bots[k] = v
      end
      v.tx, v.ty, v.tz, v.k = bx / 400, by / 400, bz / 400, SEND_EVERY + 1
      v.tyaw = wrap180(by2 * 360 / 256)
      v[B_HP], v[B_W], v[B_ALIVE] = bh, bw, b2i(fl & 48 == 0)
      v[B_MV], v[B_PIN], v[B_HEAL] = fl & 1, b2i(fl & 2 ~= 0), b2i(fl & 4 ~= 0)
      v.shove, v.adren, v.kills, v.human = fl & 8 ~= 0, fl & 256 ~= 0, bk, fl & 128 ~= 0
      v.down = fl & 16 ~= 0 and 1 or fl & 32 ~= 0 and 2 or 0
      v.swing = fl & 512 ~= 0 and (v.swing or 12)
      v.swdir = fl & 1024 ~= 0 and 1 or -1
      if t0 then v[B_TT], v[B_AX], v[B_AZ], v[B_BX], v[B_BZ], v[B_AY] = 4, t0 / 400, t1 / 400, t2 / 400, t3 / 400, t4 / 400 end
      k = k + 1
    end
  end
  for i = k, 3 do bots[i] = nil end
  bots.n = k
  bots_on = k > 0
  -- the infected
  n, at = unpack_("B", d, at)
  local new, ids = L{}, {}
  for i = 1, n do
    local id, ts, tm, zx, zy, zz, zyaw, zf, zk
    id, ts, tm, zx, zy, zz, zyaw, zf, zk, at = unpack_("<I2BBi2i2i2BBB", d, at)
    zx, zy, zz = zx / 400, zy / 400, zz / 400
    local ty, s = ts & 15, ts >> 4
    local v = by_id[id]
    if not v or v[ZT] ~= ty then
      v = L{ty, zx, zz, 1, S_IDLE, tm, zyaw * 360 / 256, rnd(40), 0, 0, 0, 0, 0, 0, 0, id, 0, 0, 0, 0, 0, 0, 1.0, CLIMB_TIME, zy, 0, 0, -1}
    end
    if s == S_DYING and v[ST] ~= S_DYING then add_blood(zx, zy, zz) end
    v.tx, v.ty, v.tz, v.k = zx, zy, zz, SEND_EVERY + 1
    v.tyaw = wrap180(zyaw * 360 / 256)
    v[ST], v[TM] = s, tm
    v[FL], v[BURN] = zf & 1, (zf & 2) * 5
    if zf & 4 ~= 0 then biled[id] = 8 end
    if ty == T_JUGGERNAUT then v[HP] = zk zmax[id] = 255
    elseif s == S_CLIMB then
      v[CH] = zk / 50
      v[CT] = CLIMB_TIME
      if v[CH] > 1.3 then v[CT] = 24 + flr(v[CH] * 26) end
    end
    add(new, v)
    ids[id] = v
  end
  zombies, by_id = new, ids
  -- sounds and messages, each exactly once
  n, at = unpack_("B", d, at)
  for i = 1, n do
    local es, ek, v
    es, ek, at = unpack_("<I2B", d, at)
    if ek == EV_SFX then v, at = unpack_("B", d, at) else v, at = unpack_("s1", d, at) end
    if sdiff(es, evack) > 0 then
      evack = es
      if ek == EV_SFX then if SOUNDS[v] then sfx_raw(SOUNDS[v]) end else say_raw(clean(v, 60)) end
    end
  end
  -- the mission ended
  if gs ~= gs0 then
    if gs == 1 then start_outro_raw()
    elseif gs == 2 then
      game_state = 2
      dead_t = 0
      if game_mode == 1 then end_survival() end
    else game_state = gs end
  end
end

local function guest_packet(d)
  local k = d:byte(1)
  host_last = tick
  if k == 83 then read_snapshot(d)
  elseif k == 76 then
    local _, proto, ph, mt, sel, bc, ez, me, n, at = unpack_("<BBBBBBBBB", d)
    if sel > 3 or n > 4 then return end
    joined = true
    host_phase, host_match, coop_sel = ph, mt, sel
    coop_bots = bc
    easy_mode = ez == 1
    local l = {}
    for i = 1, n do
      local nm, a, b, c
      nm, a, b, c, at = unpack_("<s1BBB", d, at)
      l[i] = {name = clean(nm, 10), p = min(a, 2), s = clamp(b, 3, 8), ready = c == 1}
    end
    if ph == 0 or ph == 1 then lobby = l lobby.me = me end
    if ph == 2 then for i = 1, n do names[i - 1] = l[i].name end end
  elseif k == 88 then quit_to_menu(clean(select(2, unpack_("<Bs1", d)), 40))
  elseif k == 81 then quit_to_menu("THE HOST ENDED THE GAME") end
end

local function guest_send(pad)
  if pad then
    seq = (seq + 1) & 0xFFFF
    local function s1(v) return floor(clamp(v, -1, 1) * 127 + 0.5) end
    sent[#sent + 1] = pack("<I2bbbb", pad.held, s1(pad.sx), s1(pad.sy), s1(pad.cx), s1(pad.cy))
    if #sent > 10 then table.remove(sent, 1) end
    if seq % 2 ~= 0 then return end
  elseif tick % 15 ~= 0 then return end
  local n = pad and #sent or 0
  -- the kit picked in the lobby, not what a rack has swapped in since
  net_send(1, pack("<BbBBBI2I2B", 73, loaded_match, kit_p or primary_w, kit_s or secondary_w, b2i(my_ready), evack, seq, n) .. (n > 0 and table.concat(sent) or ""))
end

-- my own Carrier, moved right away with the same rules as update_player
local function predict(pad)
  if down_state ~= 0 or pinned then
    px, py, pz = px + (own.x - px) * 0.3, py + (own.y - py) * 0.3, pz + (own.z - pz) * 0.3
    yaw = own.yaw
    moving = false
    return
  end
  inp = pad
  local sx, sy = pad.sx, pad.sy
  local mx, mz = ISO_RX * sx + ISO_UX * sy, ISO_RZ * sx + ISO_UZ * sy
  local m = sqrt(mx * mx + mz * mz)
  if m > 1 then mx, mz, m = mx / m, mz / m, 1 end
  firing = btn(KEY_R)
  local healing = have_medkit and hp < 100 and btn(KEY_DOWN)
  moving = m > 0.15 and not healing
  local sp = 0.1
  if firing then sp = 0.075 end
  if reload_t > 0 then sp = sp * 0.85 end
  if adren_t > 0 then sp = sp * 1.4 end
  if healing then sp = 0 end
  local lk = lock_id
  if tracking then yaw = wrap180(yaw + wrap180(own.yaw - yaw) * 0.5)
  elseif moving and not firing then yaw = turn_toward(yaw, atan2(mx, mz), 14) end
  if not healing then cstick_aim() end
  lock_id = lk
  aim_yaw = yaw
  inp = nil
  pvy = pvy - 0.02
  local ground
  px, py, pz, ground = map_collide(px, py, pz, mx * sp, pvy, mz * sp, 0.32, 1.6)
  if ground then pvy = 0 end
  if moving then run_t = run_t + m * 0.045 end
end
local function glide(v, ix, iy, iz, iyaw)
  if not v.k then return 0 end
  local dx, dy, dz = v.tx - v[ix], v.ty - v[iy], v.tz - v[iz]
  if abs(dx) + abs(dz) > 4 or abs(dy) > 3 then v.k = 1 end
  v[ix], v[iy], v[iz] = v[ix] + dx / v.k, v[iy] + dy / v.k, v[iz] + dz / v.k
  local d = (abs(dx) + abs(dz)) / v.k
  v[iyaw] = wrap180(v[iyaw] + wrap180(v.tyaw - v[iyaw]) / v.k)
  if v.k > 1 then v.k = v.k - 1 end
  return d
end

local function guest_update()
  frame = frame + 1
  update_storm()
  update_ekg()
  if message_t > 0 then message_t = message_t - 1 end
  if shake > 0 then shake = shake - 0.5 end
  if game_state == 1 then
    if btnp(KEY_A) or btnp(KEY_START) then enter_credits() return end
    guest_send(nil)
    update_outro()
    update_camera()
    return
  end
  if btnp(KEY_START) then menu_open = not menu_open end
  if menu_open and btnp(KEY_SELECT) then net_send(1, "Q") net_send(1, "Q") quit_to_menu() return end
  local pad = read_pad()
  if menu_open then pad = NOTHING end
  for _, k in ipairs{"muzzle_t", "tracer_t", "swing_t", "shove_anim", "hurt_t", "lure_t", "adren_t", "down_t"} do if G[k] > 0 then G[k] = G[k] - 1 end end
  if game_state == 0 then
    mission_t = mission_t + 1
    if game_mode == 1 then surv_t = surv_t + 1 elseif radio_called and finale_t > 0 then finale_t = finale_t - 1 end
    -- show my swing and shove without waiting for the host
    if down_state == 0 and not pinned and heal_t == 0 then
      if pad.edge & KEY_B ~= 0 and shove_anim == 0 then shove_anim = SHOVE_LEN end
      if weapon >= 5 and pad.held & KEY_R ~= 0 and fire_cd <= 0 then swing_t = 12 swing_dir = -swing_dir fire_cd = W_CD[weapon] end
    end
    if fire_cd > 0 then fire_cd = fire_cd - 1 end
    predict(pad)
    p_floor = floor_of(py)
    guest_send(pad)
    hist[seq & 63] = {seq = seq, x = px, y = py, z = pz}
  else
    dead_t = dead_t + 1
    guest_send(nil)
  end
  for i = 0, len(zombies) - 1 do
    local z = zombies[i]
    if glide(z, ZX, ZY, ZZ, YW) > 0.004 then z[AN] = z[AN] + 1 end
    if z[TM] > 0 then z[TM] = z[TM] - 1 end
  end
  for i = 0, len(bots) - 1 do
    local b = bots[i]
    local d = glide(b, B_X, B_Y, B_Z, B_YAW)
    if b[B_MV] == 1 then b[B_RUN] = b[B_RUN] + d * 0.45 end
    if b[B_TT] > 0 then b[B_TT] = b[B_TT] - 1 end
    if b.swing then b.swing = max(1, b.swing - 1) end
  end
  for i = 0, len(proj) - 1 do proj[i][9] = proj[i][9] + 23 end
  for i = 0, len(acid) - 1 do acid[i][2] = acid[i][2] - 1 end
  refresh_bile_list()
  update_debris()
  update_camera()
end

-- ==========================================================================================
-- MATCH FLOW
-- ==========================================================================================
local function set_mode(sel)
  game_mode, next_campaign, surv_map = 0, 0, 0
  if sel == 1 or sel == 3 then next_campaign = 1 end
  if sel >= 2 then game_mode = 1 end
  if sel == 3 then surv_map = 1 end
end
local start_mission_raw = start_mission
function start_mission()
  if coop_on then
    set_mode(coop_sel)
    menu_open = false
    if coop_role == 1 then
      coop_match = (coop_match + 1) & 127
      coop_phase = 1
      for _, p in ipairs(order) do p.q, p.ready, p.slot = {}, false, nil end
      send_lobby()
    end
  end
  start_mission_raw()
end
local function enter_lobby()
  app = APP_COOP
  coop_page = 3
  coop_phase = 0
  menu_open = false
  my_ready = false
  cur, cur_full, scope_own, no_hazard = -1, -1, false, false
  down_state = 0
  title_t = title_t or 0
  lo_spin = lo_spin or 0
  if kit_p then primary_w, secondary_w = kit_p, kit_s end
  zombies = L{}
  if music_track ~= 1 then
    music_loop("title_theme.wav")
    music_track = 1
  end
end
local enter_title_raw = enter_title
function enter_title()
  if coop_on then enter_lobby() return end
  enter_title_raw()
end

local function net_tick()
  tick = tick + 1
  local st, why = net_status()
  if st == 4 or st == 0 then quit_to_menu(why ~= "" and why or "CONNECTION LOST") return end
  for i = 1, 60 do
    local id, d = net_recv()
    if not id then break end
    -- a broken packet is dropped, it can't stop the game
    if coop_role == 1 then pcall(host_packet, id, d) elseif id == 1 then pcall(guest_packet, d) end
    if not coop_on then return end
  end
  if coop_role == 1 then
    for i = #order, 1, -1 do
      local p = order[i]
      if tick - p.last > (p.match == coop_match and TIMEOUT or TIMEOUT_LOAD) then
        net_send(p.id, "Q")
        drop_peer(p, " DROPPED OUT")
        net_advert(advert())
      end
    end
    if tick % 20 == 0 then send_lobby() end
  else
    if not joined and tick % 20 == 1 then net_send(1, pack("<BBs1s1", 72, COOP_PROTO, VERSION, my_name)) end
    if tick - host_last > (joined and TIMEOUT or 720) then quit_to_menu(joined and "LOST CONNECTION TO THE HOST" or "NO ANSWER FROM THE HOST") return end
    if joined then
      if (host_phase == 1 or host_phase == 2) and host_match ~= loaded_match and app ~= APP_LOADING then
        loaded_match = -1
        coop_match = host_match
        snap_frame = -1
        by_id, hist, sent = {}, {}, {}
        start_mission()
      elseif host_phase == 0 and app ~= APP_COOP and app ~= APP_LOADING then enter_lobby() end
      if app ~= APP_PLAY then guest_send(nil) end
    end
  end
end

local update_raw = update
function update()
  if coop_on then
    net_tick()
    if app == APP_LOADING then
      if coop_role == 1 and load_ready then
        -- hold the start until everyone has the map (or 20 s have gone by)
        local wait = false
        for _, p in ipairs(order) do if p.match ~= coop_match then wait = true end end
        inp = NOTHING
        if wait and load_t < 1200 then load_t = load_t + 1 inp = nil return end
        load_t = max(load_t, 210)
      elseif coop_role == 2 and load_ready then load_t = 210 end
      update_raw()
      inp = nil
      if load_ready and coop_role == 2 and loaded_match ~= coop_match then
        zombies = L{}
        bots = L{}
        bots_on = false
        loaded_match = coop_match
        guest_send(nil)
      end
      if app == APP_PLAY then
        coop_phase = 2
        for _, p in ipairs(order) do
          p.q = {}
          if not p.slot then seat(p) end      -- joined while the map was loading
        end
      end
      return
    end
    if app == APP_PLAY then
      if coop_role == 1 then
        host_update()
        if app == APP_PLAY and frame % SEND_EVERY == 0 then send_snapshots() end
      else guest_update() end
      return
    end
  end
  if app == APP_COOP then coop_menu_update() return end
  update_raw()
end

-- ==========================================================================================
-- DRAWING THE SQUAD
-- ==========================================================================================
local POSE_IDLE, POSE_RUN, POSE_SHOVE, POSE_HEAL = 0, 1, 2, 3
local draw_trooper_raw = draw_trooper
function draw_trooper()
  if coop_on and down_state == 2 then return end
  if coop_on and down_state == 1 then
    draw_char(0, px, py + 0.15, pz, yaw, -85, POSE_IDLE, 0, -1, 0, 1.0)
    if muzzle_t > 0 then
      calc_muzzle()
      billboard("muzzle.png", mz_x, py + 0.5, mz_z, 0.55, 0.55, frame * 37)
    end
    return
  end
  draw_trooper_raw()
end
local draw_bots_raw = draw_bots
function draw_bots()
  if not coop_on then draw_bots_raw() return end
  if game_state == 1 then return end
  for i = 0, len(bots) - 1 do
    local b = bots[i]
    if b.down ~= 2 and b[B_Y] <= dw_top and abs(b[B_X] - cam_tx) < 22 and abs(b[B_Z] - cam_tz) < 22 then
      plane_tex("shadow.png", b[B_X], b[B_Y] + 0.05, b[B_Z], 1.0, 1.0)
      if b.down == 1 then
        draw_char(0, b[B_X], b[B_Y] + 0.15, b[B_Z], b[B_YAW], -85, POSE_IDLE, 0, -1, 0, 1.0)
        if frame % 40 < 24 then billboard("glow_red.png", b[B_X], b[B_Y] + 0.9, b[B_Z], 0.7, 0.7) end
      else
        local pose, phase, sw = POSE_IDLE, frame * 0.05 + i, 0
        if b[B_HEAL] ~= 0 then pose = POSE_HEAL
        elseif b.shove then pose = POSE_SHOVE phase = 0.5
        elseif b[B_MV] == 1 then pose = POSE_RUN phase = b[B_RUN] * 4 * 3.14159 / 2 end
        if b.swing and b[B_W] >= 5 then sw = (b.swdir or 1) * (W_ARC[b[B_W]] * 0.55) * (1 - 2 * (12 - b.swing) / 12) end
        draw_char(0, b[B_X], b[B_Y], b[B_Z], b[B_YAW], 0, pose, phase, b[B_W], sw, 1.0)
        if b[B_TT] > 1 then
          local mx, my, mz = last_muzzle()
          billboard("muzzle.png", mx, my, mz, 0.7, 0.7, frame * 37)
        end
      end
    end
  end
end
local overlay_raw = draw_bots_overlay
function draw_bots_overlay()
  if not coop_on then overlay_raw() return end
  if game_state == 1 then return end
  for i = 0, len(bots) - 1 do
    local b = bots[i]
    local slot = b[B_SLOT]
    local col, name = SLOT_COL[slot], coop_name(slot)
    if b[B_TT] > 0 then
      local ax, ay, av = world_to_screen(b[B_AX], b[B_AY], b[B_AZ])
      local bx, by, bv = world_to_screen(b[B_BX], b[B_AY], b[B_BZ])
      if av and bv then line(ax, ay, bx, by, rgba(255, 230, 150, 200)) end
    end
    if b.down ~= 2 and b[B_Y] <= floor_of(cam_ty) * FLOOR_H + 1.5 then
      local sx, sy, v = world_to_screen(b[B_X], b[B_Y] + 2.2, b[B_Z])
      if v and sx > 0 and sx < 400 and sy > 0 and sy < 240 then
        local t = name
        if (b[B_PIN] == 1 or b.down == 1) and frame % 40 < 20 then t = "HELP!" end
        print_center(t, sx, sy - 8, col)
        if b.down == 0 then
          rectfill(sx - 12, sy + 2, 24, 3, rgba(0, 0, 0, 160))
          rectfill(sx - 12, sy + 2, 24 * b[B_HP] / 100, 3, col)
        end
      end
    end
    local y = 196 - i * 11
    circfill(12, y + 3, 3, col)
    local s = name .. "  " .. flr(b[B_HP])
    if b.down == 1 then s = name .. "  DOWN" elseif b.down == 2 then s = name .. "  DEAD" elseif b[B_PIN] == 1 then s = name .. "  PINNED" end
    if abs(b[B_Y] - py) > 2.5 and campaign == 1 then s = s .. "  " .. (floor_of(b[B_Y]) + 1) .. "F" end
    print(s, 19, y, col)
  end
end
local radar_raw = bot_draw_radar
function bot_draw_radar()
  if not coop_on then radar_raw() return end
  for i = 0, len(bots) - 1 do
    local b = bots[i]
    if b.down ~= 2 and (b.down == 0 or frame % 30 < 18) then
      local x, y, v = radar_point(b[B_X], b[B_Z])
      local c = b.down == 1 and 0xFF3020 or SLOT_COL[b[B_SLOT]]
      if v then if abs(b[B_Y] - py) > 2.5 then circ(x, y, 3, c) else circfill(x, y, 3, c) end end
    end
  end
end

local hud_raw = draw_top_hud
function draw_top_hud()
  hud_raw()
  if not coop_on or app ~= APP_PLAY then return end
  if game_state == 0 then
    if down_state == 1 then
      print_center("YOU'RE DOWN", 200, 96, 0xFF5040, 2)
      print_center("BLEEDING OUT  " .. flr(down_t / 60) .. "   L/R: PISTOL", 200, 122, 0xE8E0CC)
    elseif down_state == 2 then
      rectfill(0, 92, 400, 46, rgba(0, 0, 0, 150))
      print_center("YOU DIED", 200, 98, 0xFF5040, 2)
      print_center("REJOINING IN " .. (flr(down_t / 60) + 1), 200, 122, 0xE8E0CC)
    end
    if waiting_board then print_center("WAITING FOR THE WHOLE SQUAD", 200, 64, 0xFFD040) end
  else
    -- the squad's score
    local y = game_state == 1 and 122 or 188
    print_center(coop_name(my_slot) .. " " .. my_kills, 200, y, SLOT_COL[my_slot])
    for i = 0, len(bots) - 1 do
      local k = bots[i].kills
      if coop_role == 1 then k = CTX[i] and CTX[i].my_kills end
      print_center(coop_name(bots[i][B_SLOT]) .. " " .. (k or 0), 200, y + 11 + i * 11, SLOT_COL[bots[i][B_SLOT]])
    end
    if game_state == 2 and coop_role == 2 and dead_t > 50 then
      rectfill(60, 160, 280, 12, 0x000000)
      print_center("WAITING FOR THE HOST", 200, 164, 0xC8D0D8)
    end
  end
  if menu_open then
    rectfill(0, 92, 400, 56, rgba(0, 0, 0, 200))
    print_center("MENU", 200, 100, 0xFFFFFF, 2)
    print_center(coop_role == 1 and "START: BACK    SELECT: END MATCH, TO LOBBY" or "START: BACK    SELECT: LEAVE THE GAME", 200, 128, 0xC8D0D8)
    print_center("THE GAME KEEPS RUNNING", 200, 140, 0x8A949E)
  end
end

-- ==========================================================================================
-- MENUS: 0 how to connect, 1 host or join, 2 games found, 3 the lobby
-- ==========================================================================================
coop_page = 0
coop_kind = 1
coop_cur = 0
coop_bots = 0
local found = {}
local scan_t = 0
local typed_t = 0

function coop_open_menu()
  app = APP_COOP
  coop_page = 0
  coop_cur = 0
  lo_spin = lo_spin or 0
end
local function go_host()
  coop_error = ""
  my_name = net_name()
  coop_role = 1
  peers, order = {}, {}
  coop_match = irnd(0, 99)
  coop_sel = min(coop_sel, 3)
  easy_mode = load("easy_mode") == 1
  tank_bars = load("tank_bars_off") ~= 1
  if not net_open(coop_kind, true, advert()) then
    local _, why = net_status()
    coop_error = why
    return
  end
  coop_on, tick, coop_guests = true, 0, 0
  names[0], my_slot = my_name, 0
  kit_p, kit_s = primary_w, secondary_w
  enter_lobby()
end
local function go_find()
  coop_error = ""
  my_name = net_name()
  if not net_open(coop_kind, false) then
    local _, why = net_status()
    coop_error = why
    return
  end
  coop_page, coop_cur, found, scan_t = 2, 0, {}, 0
end
local function go_join(what)
  if not net_join(what) then
    local _, why = net_status()
    net_close()
    coop_error = why ~= "" and why or "COULD NOT JOIN"
    coop_page, coop_cur = 1, 1
    return
  end
  coop_on, coop_role, joined, tick, host_last = true, 2, false, 0, 0
  host_phase, host_match, loaded_match, evack, seq, sent = 0, 0, -1, 0, 0, {}
  tank_bars = load("tank_bars_off") ~= 1
  kit_p, kit_s = primary_w, secondary_w
  lobby = {}
  enter_lobby()
end

local function rows()
  if coop_page == 0 then return {"LOCAL WIRELESS", "WI-FI / ONLINE", "BACK"} end
  if coop_page == 1 then
    local t = {"HOST A GAME", "JOIN A GAME"}
    if coop_kind == 2 then t[3] = "ONLINE SERVER" end
    t[#t + 1] = "BACK"
    return t
  end
  local t = {}
  for i, r in ipairs(found) do t[i] = r.text end
  if coop_kind == 2 then t[#t + 1] = "TYPE A ROOM CODE OR ADDRESS" end
  t[#t + 1] = "BACK"
  return t
end
local function back()
  sfx("back.wav")
  coop_error = ""
  if coop_page == 0 then enter_title() return end
  if coop_page == 2 then net_close() end
  coop_page = coop_page - 1
  coop_cur = 0
end
local function lobby_update()
  if btnp(KEY_UP) then kit_p = (kit_p + 2) % 3 sfx("menu.wav") end
  if btnp(KEY_DOWN) then kit_p = (kit_p + 1) % 3 sfx("menu.wav") end
  if btnp(KEY_LEFT) then kit_s = 3 + (kit_s + 2) % 6 sfx("menu.wav") end
  if btnp(KEY_RIGHT) then kit_s = 3 + (kit_s - 2) % 6 sfx("menu.wav") end
  primary_w, secondary_w = kit_p, kit_s
  if btnp(KEY_B) then
    sfx("back.wav")
    if coop_role == 1 then for _, p in ipairs(order) do net_send(p.id, "Q") net_send(p.id, "Q") end else net_send(1, "Q") net_send(1, "Q") end
    leave()
    app = APP_COOP
    coop_page, coop_cur = 1, 0
    return
  end
  local go = btnp(KEY_A) or btnp(KEY_START) or touch_tap(8, 196, 304, 24)
  if coop_role == 2 then
    if go and joined then my_ready = not my_ready sfx("menu.wav") end
    return
  end
  local s0 = coop_sel
  if btnp(KEY_L) then coop_sel = (coop_sel + 3) % 4 end
  if btnp(KEY_R) then coop_sel = (coop_sel + 1) % 4 end
  if s0 ~= coop_sel then sfx("menu.wav") net_advert(advert()) end
  if btnp(KEY_X) then bot_count = (bot_count + 1) % 4 save("bot_count", bot_count) sfx("menu.wav") end
  if btnp(KEY_Y) then easy_mode = not easy_mode save("easy_mode", b2i(easy_mode)) sfx("menu.wav") end
  build_lobby()
  if go then sfx("objective.wav") start_mission() end
end
function coop_menu_update()
  frame = frame + 1
  title_t = title_t + 1
  lo_spin = (lo_spin or 0) + 1
  if coop_page == 3 then lobby_update() return end
  if coop_page == 2 then
    if scan_t % 90 == 0 then net_scan() end
    scan_t = scan_t + 1
    found = {}
    for i, r in ipairs(net_rooms()) do
      local nm, n, sel, ver = r:match("^([^|]*)|(%d)|(%d)|(.*)$")
      if nm and tonumber(sel) < 4 then
        found[#found + 1] = {i = i, text = ("%s  %d/4  %s"):format(clean(nm, 10), n, MODE_NAME[tonumber(sel)]), ver = clean(ver, 8), full = tonumber(n) >= 4}
      end
    end
  end
  local r = rows()
  if coop_cur >= #r then coop_cur = #r - 1 end
  if btnp(KEY_UP) then coop_cur = (coop_cur + #r - 1) % #r sfx("menu.wav") end
  if btnp(KEY_DOWN) then coop_cur = (coop_cur + 1) % #r sfx("menu.wav") end
  local go = btnp(KEY_A)
  for i = 0, #r - 1 do if touch_tap(8, 26 + i * 26, 304, 23) then coop_cur = i go = true end end
  if btnp(KEY_B) then back() return end
  if not go then return end
  local t = r[coop_cur + 1]
  if t == "BACK" then back() return end
  sfx("objective.wav")
  if coop_page == 0 then
    coop_kind = coop_cur + 1
    coop_page, coop_cur, coop_error = 1, 0, ""
  elseif coop_page == 1 then
    if coop_cur == 0 then go_host()
    elseif coop_cur == 1 then go_find()
    else
      local s = keyboard("Relay server address (name or IP)", net_server(), 60)
      if s then net_server((s:gsub("%s", ""))) end
    end
  else
    local g = found[coop_cur + 1]
    if g then
      if g.ver ~= VERSION then coop_error = "THAT GAME IS VERSION " .. g.ver
      elseif g.full then coop_error = "THAT GAME IS FULL"
      else go_join(g.i) end
    else
      local s = keyboard("Room code, or the host's address", "", 40)
      if s and #s > 0 then go_join((s:gsub("%s", ""))) end
    end
  end
end

local function draw_coop_top()
  cls(0x0A0C10)
  camera(3.0, 1.75, 3.0, -0.35, 1.05, -0.35, 4, 55)
  fog(0x0A0C10, 7, 16)
  light(0.55, 0.6)
  model_draw("barracks.glb", 0, 0, 0, 0, 0, 0, 1.0)
  local spots = {{0, 0, 45}, {-0.9, 0.9, 30}, {1.0, -1.0, 42}, {-1.2, -1.2, 54}}
  local n = coop_page == 3 and max(1, #lobby) or 1
  for i = 1, n do
    local q = lobby[i]
    local w = primary_w
    if coop_page == 3 and q then w = q.p end
    draw_char(0, spots[i][1], 0, spots[i][2], spots[i][3], 0, 0, lo_spin * 0.05 + i, w, 0, 1.0)
    if coop_page == 3 and q then
      local x, y, v = world_to_screen(spots[i][1], 2.15, spots[i][2])
      if v then print_center(q.name, x, y, SLOT_COL[i - 1]) end
    end
  end
  billboard("glow.png", 0.2, 1.93, -0.4, 0.35, 0.35)
  fog_off()
  rectfill(0, 0, 400, 34, rgba(0, 0, 0, 170))
  print("CO-OP", 12, 8, 0xE0B040, 2)
  if coop_page == 3 then
    print(coop_role == 1 and "YOU ARE THE HOST" or joined and "WAITING FOR THE HOST TO DEPLOY" or "CONNECTING...", 12, 24, 0x9AE0FF)
    local code = coop_role == 1 and net_code() or ""
    if code ~= "" then
      print("ROOM CODE", 300, 6, 0x9AA4AE)
      print(code, 300, 17, 0xFFD040, 2)
    elseif coop_role == 1 and coop_kind == 2 then print("ADDRESS " .. net_address(), 220, 12, 0xFFD040) end
  else print("UP TO 4 CARRIERS, ONE 3DS EACH", 12, 24, 0x9AE0FF) end
end
local PAGE_TITLE = {[0] = "HOW ARE YOU PLAYING?", "HOST OR JOIN?", "GAMES FOUND"}
local PAGE_HELP = {[0] = "Local wireless: 3DS systems in the same room. Wi-Fi: the same network, or over the internet.",
  "One player hosts. Everyone else joins.", "Games show up here on their own after a few seconds."}
local function draw_coop_bottom()
  cls(0x0E1114)
  rectfill(0, 0, 320, 18, 0x1E242C)
  if coop_page ~= 3 then
    print(PAGE_TITLE[coop_page], 8, 5, 0xE0B040)
    for i, t in ipairs(rows()) do
      local y, sel = 26 + (i - 1) * 26, coop_cur == i - 1
      if y < 180 then
        rectfill(8, y, 304, 23, sel and 0x3A2A24 or 0x22262C)
        rect(8, y, 304, 23, sel and 0xC8191F or 0x4A4E54)
        print(t, 16, y + 8, sel and 0xF2EADA or 0xB8B0A0)
        if t == "ONLINE SERVER" then
          local s = net_server()
          print(s == "" and "NOT SET" or s:sub(1, 24), 128, y + 8, s == "" and 0xE04040 or 0x80FF90)
        end
      end
    end
    if coop_page == 2 and #found == 0 then print("SEARCHING" .. ("."):rep(flr(scan_t / 20) % 4), 220, 5, 0x7FE0FF) end
    if coop_error ~= "" then print_wrap(coop_error, 8, 190, 304, 0xFF6040) else print_wrap(PAGE_HELP[coop_page], 8, 190, 304, 0x8A939C) end
    print("Up/Down choose   A select   B back", 20, 226, 0x6A747E)
    return
  end
  print(MODE_KIND[coop_sel] .. " - " .. MODE_NAME[coop_sel], 8, 5, 0xE0B040)
  for i = 1, 4 do
    local y, q = 24 + (i - 1) * 24, lobby[i]
    rectfill(8, y, 304, 21, 0x1A1E24)
    circfill(18, y + 10, 4, q and SLOT_COL[i - 1] or 0x30363E)
    if q then
      print(q.name, 28, y + 7, 0xF2EADA)
      print(W_NAME[q.p] .. " + " .. W_NAME[q.s], 104, y + 7, 0x9AA4AE)
      print(i == 1 and "HOST" or q.ready and "READY" or "...", 274, y + 7, (i == 1 or q.ready) and 0x80FF90 or 0x8A949E)
    else
      local nb = coop_role == 1 and bot_count or coop_bots
      print(i - #lobby <= nb and "BOT" or "OPEN", 28, y + 7, 0x5A626A)
    end
  end
  print("Up/Down " .. W_NAME[primary_w], 8, 126, 0xC8D0D8)
  print("Left/Right " .. W_NAME[secondary_w], 150, 126, 0xC8D0D8)
  if coop_role == 1 then
    print("L/R  MISSION", 8, 144, 0xC8D0D8)
    print("X  BOTS " .. bot_count, 150, 144, 0xC8D0D8)
    print("Y  " .. (easy_mode and "EASY" or "NORMAL"), 236, 144, 0xC8D0D8)
    if coop_kind == 2 then
      local code = net_code()
      if code ~= "" then print("Friends type the room code: " .. code, 8, 162, 0xFFD040)
      else print("Same Wi-Fi: friends see this game.", 8, 162, 0x8A949E) print("Online: set a server, or forward UDP 24872.", 8, 174, 0x8A949E) end
    end
  else print((easy_mode and "EASY" or "NORMAL") .. "   BOTS " .. coop_bots, 8, 144, 0x8A949E) end
  rectfill(8, 196, 304, 24, 0x2E4A34)
  rect(8, 196, 304, 24, 0x80FF90)
  local t = "DEPLOY"
  if coop_role == 2 then t = not joined and "CONNECTING..." or my_ready and "READY - WAITING" or "READY UP" end
  print_center(t, 160, 204, 0xF0FFF0, 1.5)
  print("A go   B leave", 110, 227, 0x6A747E)
end

local draw_top_raw, draw_bottom_raw = draw_top, draw_bottom
function draw_top() if app == APP_COOP then draw_coop_top() else draw_top_raw() end end
function draw_bottom()
  if app == APP_COOP then draw_coop_bottom() return end
  draw_bottom_raw()
  if coop_on and app == APP_LOADING and load_ready then print("WAITING FOR THE SQUAD", 20, 214, 0x7FE0FF) end
end

-- a fifth line on the title screen
MODE_KIND[4], MODE_NAME[4], POSTER[4] = "2-4 PLAYERS", "CO-OP", "poster_mall"
MODE_TAG[4] = "Bring the squad."
MODE_BRIEF[4] = "Every map. Bots fill the gaps."
local update_title_raw = update_title
function update_title()
  local s0 = menu_sel
  local up, dn, a = btnp(KEY_UP), btnp(KEY_DOWN), btnp(KEY_A)
  local tap = touch_tap(6, 194, 308, 22)
  if s0 == 4 or (s0 == 3 and dn) or (s0 == 0 and up) or tap then
    inp = NOTHING                     -- keep the backdrop moving, handle the choice here
    menu_sel = 0
    update_title_raw()
    inp = nil
    if app ~= APP_TITLE then return end
    if menu_sel ~= 0 then return end  -- tapped one of the other cards
    menu_sel = 4
    if s0 == 4 and up then menu_sel = 3 sfx("menu.wav")
    elseif s0 == 4 and dn then menu_sel = 0 sfx("menu.wav")
    elseif tap or (s0 == 4 and a) then
      sfx("objective.wav")
      coop_error = ""
      coop_open_menu()
    elseif s0 ~= 4 then sfx("menu.wav") end
    return
  end
  update_title_raw()
end
local title_top_raw, title_bottom_raw = draw_title_top, draw_title_bottom
function draw_title_top()
  title_top_raw()
  local sel = menu_sel == 4
  rectfill(20, 206, 200, 16, 0x0A0E18)
  if sel then rectfill(14, 206, 4, 12, 0xC8191F) end
  print("CO-OP - 2-4 PLAYERS", 24, 208, sel and 0xF2EADA or 0x8A8478)
end
function draw_title_bottom()
  title_bottom_raw()
  local sel = menu_sel == 4
  rectfill(6, 194, 308, 22, sel and 0x3A2A24 or 0x22262C)
  rect(6, 194, 308, 22, sel and 0xC8191F or 0x4A4E54)
  print("CO-OP", 14, 201, sel and 0xF2EADA or 0xB8B0A0)
  print("2-4 PLAYERS, LOCAL OR ONLINE", 66, 201, sel and 0xE0B040 or 0x8A8478)
end
