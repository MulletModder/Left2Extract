VERSION = "3.8.1"
-- Left2Extract native: drawing rewritten for the new PS1-style rigid-part characters and maps.
-- Everything else (rules, AI, director, HUD) runs as written for the original game.

-- muzzles come straight from the engine: the gun is held level in the character's frame, so the
-- muzzle point (and every tracer) starts exactly at the barrel tip the player sees
function calc_muzzle()
  local w = weapon
  if w > 4 then w = 0 end
  mz_x, mz_y, mz_z = char_muzzle(w, px, py, pz, aim_yaw)
end
function bot_muzzle(b)
  local w = b[B_W]
  if w > 4 then w = 0 end
  b[B_AX], b[B_AY], b[B_AZ] = char_muzzle(w, b[B_X], b[B_Y], b[B_Z], b[B_YAW])
end
-- tracers run from the muzzle along the aim line (not from the body)
function set_tracer(a_yaw, length)
  calc_muzzle()
  local l = max(length, 1.2)
  tracer = L{mz_x, mz_z, mz_x + sin(a_yaw) * l, mz_z + cos(a_yaw) * l}
  tracer_y = mz_y
  tracer_t = 3
end

-- C-stick (New 3DS) aims independently of movement: push it and the Carrier turns to that
-- screen direction at once, strafing while the circle pad moves him
cst_hold = 0
function cstick_aim()
  local cx, cy = cstick_x(), cstick_y()
  if cx * cx + cy * cy > 0.09 then
    local ax = ISO_RX * cx + ISO_UX * cy
    local az = ISO_RZ * cx + ISO_UZ * cy
    yaw = wrap180(atan2(ax, az))
    cst_hold = 20
    lock_id = -1
  elseif cst_hold > 0 then
    cst_hold = cst_hold - 1
  end
end

local POSE_IDLE, POSE_RUN, POSE_SHOVE, POSE_HEAL, POSE_ZWALK, POSE_ZSWING, POSE_CROUCH, POSE_POUNCE, POSE_SCREAM, POSE_SLAM, POSE_CLIMB = 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10

function draw_trooper()
  plane_tex("shadow.png", px, py + 0.05, pz, 1.0, 1.0)
  local pose, phase, w, sw = POSE_IDLE, frame * 0.05, weapon, 0
  if heal_t > 0 then pose = POSE_HEAL
  elseif shove_anim > 0 then pose = POSE_SHOVE phase = 1 - shove_anim / (SHOVE_LEN or 14)
  elseif moving then pose = POSE_RUN phase = run_t * 4 * 3.14159 / 2 end
  if swing_t > 0 then
    local k = (12 - swing_t) / 12
    sw = swing_dir * (W_ARC[weapon] * 0.55) * (1 - 2 * k)
  end
  draw_char(0, px, py, pz, yaw, 0, pose, phase, w, sw, 1.0)
  if swing_t > 3 and weapon >= 5 then
    local r = W_RANGE[weapon] + 0.4
    local s = r * (2.0 + (12 - swing_t) * 0.03)
    plane_tex("swoosh.png", px, py + 1.0, pz, s, s, SWOOSH_ROT0 - yaw)
  end
  if muzzle_t > 0 and weapon < 5 then
    local mx, my, mz = last_muzzle()
    local s = 0.8
    if weapon >= 3 then s = 0.55 end
    if weapon == 1 then s = 1.0 end
    billboard("muzzle.png", mx, my, mz, s, s, frame * 37)
  end
end

function draw_one_infected(z)
  local x, zz, base = z[ZX], z[ZZ], z[ZY]
  local y, rx, ry = base, 0, z[YW]
  local st, t = z[ST], z[ZT]
  local pose = POSE_ZWALK
  local phase = z[AN] * 3.14159 / 16
  if st == S_IDLE then phase = frame * 0.03 + z[ID] end
  if st == S_SWING then pose = POSE_ZSWING phase = (z[TM] or 0) * 0.15 end
  if st == S_CLIMB then
    climb_pose(z)
    y = base + cp_y
    pose = POSE_CLIMB
  end
  if st == S_DYING then
    local k = (45 - z[TM]) / 45
    rx = -min(1, k * 2.5) * 80
    y = base - max(0, k - 0.5) * 1.2
    pose = POSE_IDLE
  end
  local kind = 1 + (z[ID] % 2)
  local sc = 1.0
  if t == T_LEAPER then
    kind = 3
    if st == S_CROUCH then pose = POSE_CROUCH elseif st == S_LEAP or st == S_PIN then pose = POSE_POUNCE end
  elseif t == T_BLOATER then
    kind = 4
    sc = 1.0 + sin(frame * 9 + z[AN]) * 0.03
  elseif t == T_SCREAMER then
    kind = 5
    if st == S_SCREAM then pose = POSE_SCREAM phase = frame * 0.3 end
  elseif t == T_JUGGERNAUT then
    kind = 6
    plane_tex("shadow.png", x, base + 0.05, zz, 2.6, 2.6)
    if st == S_SLAM then pose = POSE_SLAM phase = (z[TM] or 0) * 0.12 end
  end
  if t ~= T_JUGGERNAUT then plane_tex("shadow.png", x, base + 0.05, zz, 0.9, 0.9) end
  draw_char(kind, x, y, zz, ry, rx, pose, phase, -1, 0, sc)
  if z[FL] > 0 then billboard("blood.png", x, y + 1.1, zz, 0.7, 0.7, frame * 20) end
  if BURN and z[BURN] and z[BURN] > 0 then
    local fs = 1.0 + sin(frame * 31 + z[ID] * 40) * 0.15
    if t == T_JUGGERNAUT then fs = fs * 2 end
    billboard("fire.png", x, y + 0.9 * fs, zz, 0.9 * fs, 1.4 * fs)
  end
  if st == S_SCREAM and frame % 20 < 10 then billboard("glow_red.png", x, y + 2.1, zz, 1.2, 1.2) end
end

function draw_bots()
  if game_state == 1 then return end
  for i = 0, len(bots) - 1 do
    local b = bots[i]
    if b[B_Y] <= dw_top and abs(b[B_X] - cam_tx) < 22 and abs(b[B_Z] - cam_tz) < 22 then
      plane_tex("shadow.png", b[B_X], b[B_Y] + 0.05, b[B_Z], 1.0, 1.0)
      if b[B_ALIVE] == 0 then
        draw_char(0, b[B_X], b[B_Y] + 0.15, b[B_Z], b[B_YAW], -85, POSE_IDLE, 0, -1, 0, 1.0)
      else
        local pose, phase = POSE_IDLE, frame * 0.05 + i
        if b[B_HEAL] ~= 0 then pose = POSE_HEAL
        elseif b[B_MV] == 1 then pose = POSE_RUN phase = b[B_RUN] * 4 * 3.14159 / 2 end
        draw_char(0, b[B_X], b[B_Y], b[B_Z], b[B_YAW], 0, pose, phase, b[B_W], 0, 1.0)
        if b[B_TT] > 1 then
          local mx, my, mz = last_muzzle()
          billboard("muzzle.png", mx, my, mz, 0.7, 0.7, frame * 37)
        end
      end
    end
  end
end

function draw_mall_world()
  map_draw(floor_of(cam_ty), game_state == 1 and 40 or 24)   -- the outro camera sits further back
end

-- outro: once clear of the pavement the humvee swings into the right-hand lane and follows the road out
local update_mall_outro_raw = update_mall_outro
function update_mall_outro()
  update_mall_outro_raw()
  if outro_t > 36 and hum_z > 31 then
    local dx = clamp((-2 - hum_x) * 0.05, -0.12, 0.12) * min(1, (hum_z - 31) / 6)
    hum_x = hum_x + dx
    hum_yaw = atan2(dx, hum_speed)
    px = hum_x
  end
end
-- the storefront and entrance glass is translucent; the entrance panes vanish once the humvee smashes them
function draw_mall_glass()
  map_glass(floor_of(cam_ty), 24, glass_broken)
end

-- the town is drawn by the chunked map renderer (near chunks only)
local map_draw_raw = map_draw
function map_draw(maxlayer, radius)
  map_draw_raw(maxlayer or 99, radius or 24)
end

-- loadout barracks: the Carrier holds the weapon you picked; bots hold theirs
function draw_loadout_top()
  cls(0x0A0C10)
  local w = primary_w
  if lo_col == 1 then w = secondary_w end
  camera(3.0, 1.75, 3.0, -0.35, 1.05, -0.35, 4, 55)
  fog(0x0A0C10, 7, 16)
  light(0.55, 0.6)
  model_draw("barracks.glb", 0, 0, 0, 0, 0, 0, 1.0)
  for i = 0, 4 do
    local gx = -1.3 + i * 0.62
    if i ~= primary_w and i ~= secondary_w then model_draw(W_GUN[i], gx, 1.42, -3.02, 0, 90, 0, 1.0) end
  end
  draw_char(0, 0, 0, 0, 45, 0, 0, lo_spin * 0.05, w, 0, 1.0)
  for i = 0, bot_count - 1 do
    local bx, bz = -0.9 + i * 1.9, 0.9 - i * 1.9
    if i == 2 then bx = -1.2 bz = -1.2 end
    draw_char(0, bx, 0, bz, 30 + i * 12, 0, 0, lo_spin * 0.05 + i, (primary_w + 1 + i) % 3, 0, 1.0)
  end
  billboard("glow.png", 0.2, 1.93, -0.4, 0.35, 0.35)
  fog_off()
  rectfill(0, 0, 400, 34, rgba(0, 0, 0, 170))
  print("BARRACKS", 12, 8, 0xE0B040, 2)
  print("THE CARRIER", 12, 24, 0x9AE0FF)
  local mode = "SCHMITTS CREEK"
  if next_campaign == 1 then mode = MALL_NAME end
  if game_mode == 1 then
    mode = "SURVIVAL - THE PARK"
    if surv_map == 1 then mode = "SURVIVAL - THE MAUL" end
  end
  print(mode, 200, 12, 0xC8C0A8)
  rectfill(0, 196, 400, 44, rgba(0, 0, 0, 170))
  print("PRIMARY   " .. W_NAME[primary_w], 12, 204, 0xF2EADA)
  print("SIDEARM   " .. W_NAME[secondary_w], 12, 220, 0xF2EADA)
  local bt = "BOTS: OFF"
  if bot_count > 0 then bt = "BOTS: " .. bot_count end
  print(bt, 232, 204, 0x7FE0FF)
  if lo_spin % 60 < 40 then print("A: DEPLOY", 310, 212, 0x80FF90) end
end

-- scene lighting per map, set whenever the world is drawn:
--   Schmitts Creek: night - blue moonlight, street lamps baked into the map and lighting whoever walks under them
--   The Maul: daytime - bright skylights, sunlit car park
local draw_world_raw = draw_world
function draw_world()
  if campaign == 1 then
    light(0.78, 0.42, -0.3, -1, -0.45, 0xF4F0E8, 0xFFF2D8)
  else
    light(0.42, 0.36, -0.35, -0.85, -0.4, 0x8C9AD8, 0xA8B8FF)
  end
  if muzzle_t > 0 and weapon < 5 then
    calc_muzzle()
    flash(mz_x, mz_y, mz_z, 1.0, 6)
  elseif flash_t > 6 and campaign ~= 1 then
    flash(px, py + 12, pz, 0.8, 40)   -- lightning
  else
    flash(0, 0, 0, 0)
  end
  draw_world_raw()
  flash(0, 0, 0, 0)
end

-- ==========================================================================================
-- AI DIRECTOR (L4D-style pacing)
--   It watches how stressed the Carrier is (damage taken, infected in his face, close kills,
--   being pinned) and how well he is playing (health kept, kill rate, time since last hit),
--   then cycles BUILD UP -> PEAK -> FADE -> RELAX. Mobs are sized by skill, sent from ahead
--   or behind along the objective route, specials are picked for the situation, and supplies
--   are slipped back in during quiet spells when the Carrier is hurting.
-- ==========================================================================================
AI_BUILD, AI_PEAK, AI_FADE, AI_RELAX = 0, 1, 2, 3
AI_NAME = {[0] = "BUILD UP", "PEAK", "FADE", "RELAX"}
AI_COL = {[0] = 0xE0A030, 0xE03030, 0x8A939C, 0x4A90D0}

local reset_director_raw = reset_director
function reset_director()
  reset_director_raw()
  ai_phase = AI_RELAX
  ai_t = 900                  -- a quiet start
  stress = 0
  skill = 0.5
  ai_hp = hp or 100
  ai_kills = kills or 0
  ai_since_hit = 0
  ai_calm = 0
  ai_mob_t = 240
  ai_horde_t = 3600
  ai_special_t = 1500
  ai_jugg_t = 9000
  ai_item_t = 0
  ai_eval_t = 300
  ai_kill_win = 0
  ai_peak_t = 0
end

local function ai_near_threats()
  local near, attacking = 0, 0
  for i = 0, len(zombies) - 1 do
    local z = zombies[i]
    if z[ST] ~= S_IDLE and z[ST] ~= S_DYING and abs(z[ZY] - py) < 2.5 then
      local d = dist2d(px, pz, z[ZX], z[ZZ])
      if d < 10 then near = near + 1 end
      if d < 3 then attacking = attacking + 1 end
    end
  end
  return near, attacking
end

local function ai_specials_alive()
  local n = 0
  for i = 0, len(zombies) - 1 do
    local t = zombies[i][ZT]
    if t ~= T_SHAMBLER and zombies[i][ST] ~= S_DYING then n = n + 1 end
  end
  return n
end

-- spawn point ahead (toward the objective) or behind the Carrier, off-screen
local function ai_find_spawn(min_d, max_d, ahead)
  if campaign == 1 then return find_spawn_mall() end
  local ox, oz = objective_target()
  local base = atan2(ox - px, oz - pz)
  if not ahead then base = base + 180 end
  for t = 0, 15 do
    local a = base + rnd(110) - 55
    if t > 9 then a = rnd(360) end
    local d = min_d + rnd(max_d - min_d)
    local x, z = px + sin(a) * d, pz + cos(a) * d
    if abs(x) < 40 and abs(z) < 40 and open_ground(x, 0, z) then
      spawn_x, spawn_y, spawn_z = x, 0, z
      return true
    end
  end
  return false
end

local function ai_mob(count, ahead)
  if not ai_find_spawn(15, 24, ahead) then return end
  local bx, bz = spawn_x, spawn_z
  for i = 1, count do
    if len(zombies) >= MAX_INFECTED then break end
    local x, z = bx + rnd(4) - 2, bz + rnd(4) - 2
    if not open_ground(x, spawn_y, z) then x, z = bx, bz end
    spawn_infected(T_SHAMBLER, x, z, true)
  end
end

-- pick the special that will hurt most right now
local function ai_special(near)
  local t = T_SCREAMER
  local alone = true
  if bots_on and bots then
    for i = 0, len(bots) - 1 do
      local b = bots[i]
      if b[B_ALIVE] ~= 0 and dist2d(px, pz, b[B_X], b[B_Z]) < 7 then alone = false end
    end
  end
  if alone and rnd(1) < 0.55 then t = T_LEAPER
  elseif near >= 4 then t = T_BLOATER
  elseif rnd(1) < 0.5 then t = T_LEAPER end
  if count_type(t) > 0 then t = ({[T_LEAPER] = T_BLOATER, [T_BLOATER] = T_SCREAMER, [T_SCREAMER] = T_LEAPER})[t] end
  if count_type(t) > 0 then return end
  if ai_find_spawn(14, 22, rnd(1) < 0.5) then spawn_infected(t, spawn_x, spawn_z, true) end
end

-- supplies: bring back a used medkit / adrenaline near the route when the Carrier is hurting
local function ai_items()
  if hp < 45 and not have_medkit then
    local best, bd = -1, 999
    for i = 0, len(medkits) - 1 do
      local m = medkits[i]
      local d = dist2d(px, pz, m[0], m[1])
      if m[2] == 0 and d < bd then best, bd = i, d end
    end
    if best >= 0 then medkits[best][2] = 1 say("Supplies spotted - check the radar.") return end
  end
  if not have_adren and rnd(1) < 0.5 then
    for i = 0, len(adren_pickups) - 1 do
      if adren_pickups[i][2] == 0 then adren_pickups[i][2] = 1 return end
    end
  end
end

function update_ai_director()
  local near, attacking = ai_near_threats()
  ud_near = near
  -- survivor stress
  local dmg = max(0, ai_hp - hp)
  ai_hp = hp
  local dk = kills - ai_kills
  ai_kills = kills
  ai_kill_win = ai_kill_win + dk
  if dmg > 0 then stress = stress + dmg * 0.013 ai_since_hit = 0 else ai_since_hit = ai_since_hit + 1 end
  if dk > 0 and near > 0 then stress = stress + dk * 0.02 end
  stress = stress + near * 0.0005 + attacking * 0.0015
  if pinned then stress = stress + 0.01 end
  if attacking == 0 and near <= 1 then ai_calm = ai_calm + 1 else ai_calm = 0 end
  if ai_calm > 120 then stress = stress - 0.0022 end
  stress = clamp(stress, 0, 1)
  intensity = stress          -- the rest of the game (music, HUD, storm) reads this

  -- skill: re-evaluated every 5 s
  ai_eval_t = ai_eval_t - 1
  if ai_eval_t <= 0 then
    ai_eval_t = 300
    local s = (hp / 100 - 0.55) * 0.08 + min(ai_kill_win, 12) * 0.004 + min(ai_since_hit, 1800) / 1800 * 0.03 - 0.02
    if pinned then s = s - 0.04 end
    skill = clamp(skill + s, 0.15, 1)
    ai_kill_win = 0
  end

  local bot_k = 1
  if bots_on then bot_k = 1.35 + coop_guests * 0.2 end
  ai_t = ai_t - 1
  ai_special_t = ai_special_t - 1
  ai_jugg_t = ai_jugg_t - 1
  local prev = ai_phase

  if ai_phase == AI_BUILD then
    ai_mob_t = ai_mob_t - 1
    ai_horde_t = ai_horde_t - 1
    if ai_mob_t <= 0 then
      if len(zombies) < MAX_INFECTED - 6 then ai_mob(flr((3 + rnd(4)) * (0.7 + skill * 0.8) * bot_k), rnd(1) < 0.65) end
      ai_mob_t = flr((420 + rnd(300)) * (1.25 - skill * 0.6))
    end
    if ai_horde_t <= 0 then
      say("Horde incoming!")
      sfx("scream.wav")
      local n = flr((12 + rnd(6)) * (0.75 + skill * 0.6) * bot_k)
      ai_mob(flr(n * 0.6), true)
      ai_mob(n - flr(n * 0.6), false)
      ai_horde_t = flr((4200 + rnd(2400)) * (1.2 - skill * 0.4))
    end
    if ai_special_t <= 0 then
      if ai_specials_alive() < 2 + flr(skill * 1.5) then ai_special(near) end
      ai_special_t = flr((1500 + rnd(900)) * (1.3 - skill * 0.6))
    end
    if ai_jugg_t <= 0 and skill > 0.6 and hp > 60 and count_type(T_JUGGERNAUT) == 0 then
      spawn_juggernaut()
      ai_jugg_t = 14400
    end
    local peak_at = 0.7 + skill * 0.2
    if stress >= peak_at then ai_phase = AI_PEAK ai_t = 240 + flr(skill * 120) end
  elseif ai_phase == AI_PEAK then
    -- hold the pressure for a few seconds, no new mobs
    if ai_t <= 0 then ai_phase = AI_FADE ai_t = 1800 end
  elseif ai_phase == AI_FADE then
    -- let the survivors mop up before anything else arrives
    if (stress < 0.25 and near < 3) or ai_t <= 0 then
      ai_phase = AI_RELAX
      ai_t = flr(1800 + rnd(900) - skill * 600)
      ai_item_t = 300
    end
  else
    if ai_item_t > 0 then
      ai_item_t = ai_item_t - 1
      if ai_item_t == 0 then ai_items() end
    end
    if ai_t <= 0 then
      ai_phase = AI_BUILD
      ai_mob_t = 60
      if ai_horde_t > 2400 and rnd(1) < 0.35 + skill * 0.3 then ai_horde_t = 600 end
    end
  end
  if prev ~= ai_phase then
    if ai_phase == AI_RELAX then say("It's gone quiet...") end
    if ai_phase == AI_BUILD and prev == AI_RELAX then say("Something's stirring.") end
  end
  -- keep the old phase names in step for anything that reads them
  if ai_phase == AI_BUILD then dir_phase = 0 elseif ai_phase == AI_PEAK then dir_phase = 1 else dir_phase = 2 end
end

local update_director_raw = update_director
function update_director()
  if game_mode == 1 or radio_called or ai_phase == nil then
    update_director_raw()     -- survival's escalating clock and the radio finale keep their own scripts
    stress = intensity
    return
  end
  update_ai_director()
end

-- a thin stress strip under the bottom title bar, coloured by the director's phase
local draw_game_bottom_raw = draw_game_bottom
function draw_game_bottom()
  draw_game_bottom_raw()
  if ai_phase == nil or game_mode == 1 then return end
  rectfill(0, 18, 320, 3, 0x0C0F12)
  rectfill(0, 18, 320 * clamp(stress, 0, 1), 3, AI_COL[ai_phase])
end

-- ==========================================================================================
-- LIGHT SHOVE: a quick shoulder check. Gun stays up, the leading shoulder drives in,
-- short stagger and a modest push; faster to recover so it can be chained.
-- ==========================================================================================
SHOVE_LEN = 10
function do_shove()
  shove_cd = 26
  shove_anim = SHOVE_LEN
  sfx("shove.wav")
  if bots_on then bot_shove_free() end
  if pinned then
    pinned = false
    for i = 0, len(zombies) - 1 do
      local z = zombies[i]
      if z[ST] == S_PIN then
        z[ST] = S_STAGGER z[TM] = 80 z[CD] = 240
        z[VX] = sin(yaw) * 0.28 z[VZ] = cos(yaw) * 0.28
      end
    end
    say("Shook it off!")
  end
  for i = 0, len(zombies) - 1 do
    local z = zombies[i]
    if z[ST] ~= S_DYING and abs(z[ZY] - py) < 1.8 then
      local dx, dz = z[ZX] - px, z[ZZ] - pz
      local d = sqrt(dx * dx + dz * dz)
      if d < 1.9 and abs(wrap180(atan2(dx, dz) - yaw)) < 70 then
        if z[ZT] == T_JUGGERNAUT then
          damage_zombie(z, 5, yaw, 0)
        else
          z[VX] = dx / (d + 0.01) * 0.18
          z[VZ] = dz / (d + 0.01) * 0.18
          z[ST] = S_STAGGER
          z[TM] = 34
          damage_zombie(z, 5, yaw, 0)
        end
      end
    end
  end
end

-- ==========================================================================================
-- TITLE: a fixed, low camera on Schmitts Creek's main street at night. The Carrier stands
-- under a street lamp in the foreground while the infected shamble up the road behind him,
-- fading out of the fog. Bottom screen: pick a mode beside a poster of the campaign.
-- ==========================================================================================
POSTER = {[0] = "poster_town", "poster_mall", "poster_town", "poster_mall"}
MODE_NAME = {[0] = "SCHMITTS CREEK", "THE MAUL", "THE PARK", "THE MAUL"}
MODE_KIND = {[0] = "CAMPAIGN 1", "CAMPAIGN 2", "SURVIVAL", "SURVIVAL"}
MODE_TAG = {[0] = "Stuck, without a paddle.", "Shop till' you drop.", "Hold the park as long as you can.", "Three storeys, no exit. Hold out."}
MODE_BRIEF = {[0] = "Restore power, find the supply case, call evac.", "Midday. 3 storeys. Wire the relays.", "Endless waves. Medals at 4, 7 and 10 minutes.", "Endless waves on three floors. Medals at 4, 7 and 10 minutes."}

local TCAM = {-1.1, 1.05, 24.6, 0.7, 1.45, 12.0}
local CARRIER = {1.55, 19.6, -24}

local function title_horde_reset(z, first)
  z.x = rnd(7.5) - 3.2
  z.z = first and (rnd(22) - 10) or (-12 - rnd(6))
  z.sp = 0.010 + rnd(0.008)
  z.ph = rnd(6.28)
  z.kind = 1 + irnd(0, 1)
  if rnd(1) < 0.08 then z.kind = 4 end      -- the odd Bloater
  z.yaw = 180 + rnd(30) - 15
end

local enter_title_raw = enter_title
function enter_title()
  enter_title_raw()
  zombies = L{}                 -- the backdrop horde is staged, not simulated
  title_horde = {}
  for i = 1, 13 do local z = {} title_horde_reset(z, true) title_horde[i] = z end
end

local update_title_raw = update_title
function update_title()
  -- the stock title used 4 wide cards; the new bottom screen has narrower ones
  update_title_raw()
  for i = 0, 3 do
    if touch_tap(6, 26 + i * 42, 150, 38) and menu_sel ~= i then menu_sel = i sfx("menu.wav") end
  end
  if title_horde then
    for _, z in ipairs(title_horde) do
      z.z = z.z + z.sp
      z.x = z.x + sin(z.yaw) * z.sp * 0.3
      z.ph = z.ph + z.sp * 9
      if z.z > 14.5 then title_horde_reset(z, false) end
    end
  end
end

function draw_title_top()
  local sway = sin(title_t * 0.7) * 0.02
  light(0.42, 0.36, -0.35, -0.85, -0.4, 0x8C9AD8, 0xA8B8FF)
  if flash_t > 6 then flash(0, 14, 10, 0.9, 40) else flash(0, 0, 0, 0) end
  camera(TCAM[1] + sway, TCAM[2] + sway * 0.5, TCAM[3], TCAM[4], TCAM[5], TCAM[6], 0, 46)
  fog(0x0A0E18, 10, 34)
  map_draw(99, 40)
  if title_horde then
    for _, z in ipairs(title_horde) do
      draw_char(z.kind, z.x, 0, z.z, z.yaw, 0, POSE_ZWALK, z.ph, -1, 0, 1.0)
    end
  end
  plane_tex("shadow.png", CARRIER[1], 0.05, CARRIER[2], 1.0, 1.0)
  draw_char(0, CARRIER[1], 0, CARRIER[2], CARRIER[3], 0, 0, title_t * 0.04, 0, 0, 1.0)
  flash(0, 0, 0, 0)
  fog_off()
  -- letterbox + a dark wash on the left for the menu
  rectfill(0, 0, 400, 14, 0x000000)
  rectfill(0, 226, 400, 14, 0x000000)
  rectfill(0, 14, 230, 212, rgba(0, 0, 0, 70))
  draw_storm_overlay()
  spr("logo.png", 22, 18)
  for i = 0, 3 do
    local y = 128 + i * 20
    local c = 0x8A8478
    if i == menu_sel then
      c = 0xF2EADA
      rectfill(14, y - 2, 4, 12, 0xC8191F)
    end
    print(MODE_KIND[i] .. " - " .. MODE_NAME[i], 24, y, c)
  end
  if title_t % 60 < 40 then print("PRESS A", 24, 210, 0xC8C0A8) end
  print("v" .. VERSION, 396 - 7 * (#VERSION + 1), 229, 0x6A747E)
end

function draw_title_bottom()
  cls(0x0E1114)
  rectfill(0, 0, 320, 18, 0x1E242C)
  print("SELECT A MODE", 8, 5, 0xE0B040)
  print("v" .. VERSION, 312 - 7 * (#VERSION + 1), 5, 0x6A747E)
  for i = 0, 3 do
    local y = 26 + i * 42
    local sel = menu_sel == i
    rectfill(6, y, 150, 38, sel and 0x3A2A24 or 0x22262C)
    rect(6, y, 150, 38, sel and 0xC8191F or 0x4A4E54)
    print(MODE_KIND[i], 14, y + 6, sel and 0xE0B040 or 0x8A8478)
    print(MODE_NAME[i], 14, y + 20, sel and 0xF2EADA or 0xB8B0A0)
  end
  -- the poster of the highlighted mode
  local p = POSTER[menu_sel] .. "_s.png"
  rectfill(162, 24, 154, 104, 0x000000)
  spr(p, 164, 26)
  if menu_sel == 2 or menu_sel == 3 then
    rectfill(164, 26, 150, 12, rgba(0, 0, 0, 170))
    print("SURVIVAL", 168, 28, 0xE0B040)
  end
  print_wrap(MODE_TAG[menu_sel], 162, 134, 154, 0xF2EADA)
  print_wrap(MODE_BRIEF[menu_sel], 162, 158, 154, 0xA8A090)
  local best = nil
  if menu_sel == 2 and best_survival and best_survival > 0 then best = best_survival end
  if menu_sel == 3 and best_survival_mall and best_survival_mall > 0 then best = best_survival_mall end
  if best then print("Best " .. fmt_time(best), 162, 204, 0x7FE0FF) end
  print("Up/Down choose   A select (or tap)", 20, 222, 0x6A747E)
end

-- ==========================================================================================
-- LOADING: the campaign poster fills the top screen while the map comes off the card
-- ==========================================================================================
APP_LOADING = 9
local start_mission_raw = start_mission
function start_mission()
  app = APP_LOADING
  load_t = 0
  load_ready = false
  load_mode = 0
  if game_mode == 1 then load_mode = 2 + surv_map elseif next_campaign == 1 then load_mode = 1 end
end

local update_raw = update
function update()
  if app == APP_LOADING then
    load_t = load_t + 1
    if load_t == 3 then
      start_mission_raw()        -- loads the map, resets everything, sets app = APP_PLAY
      app = APP_LOADING
      load_ready = true
    end
    if load_ready and (load_t >= 210 or (load_t > 45 and (btnp(KEY_A) or btnp(KEY_START)))) then
      app = APP_PLAY
      sfx("objective.wav")
    end
    return
  end
  update_raw()
end

local draw_top_raw = draw_top
function draw_top()
  if app == APP_LOADING then
    cls(0x000000)
    spr(POSTER[load_mode] .. ".png", 20, 0)
    if load_mode >= 2 then
      rectfill(20, 0, 360, 16, rgba(0, 0, 0, 180))
      print_center("SURVIVAL", 200, 4, 0xE0B040)
    end
    return
  end
  draw_top_raw()
end

local TIPS = {
  "Shove (B) is a quick shoulder check - chain it to clear space.",
  "The C-stick aims on its own while you move with the circle pad.",
  "When it goes quiet, the director is planning something. Heal up.",
  "Leapers hunt the one who strays from the group.",
  "Bile draws the horde onto whatever it splashes.",
  "Kill a Bloater from range - the burst blinds you.",
  "Ammo crates refill your reserves, but not your sidearm.",
}
local draw_bottom_raw = draw_bottom
function draw_bottom()
  if app == APP_LOADING then
    cls(0x0B0D10)
    rectfill(0, 0, 320, 18, 0x1E242C)
    print(MODE_KIND[load_mode], 8, 5, 0xE0B040)
    print("v" .. VERSION, 312 - 7 * (#VERSION + 1), 5, 0x6A747E)
    print(MODE_NAME[load_mode], 20, 40, 0xF2EADA, 2)
    print(MODE_TAG[load_mode], 20, 70, 0xC8C0A8)
    if easy_mode then print("EASY MODE", 20, 88, 0x80FF90) end
    print_wrap(TIPS[1 + (load_mode + flr(load_t / 240)) % #TIPS], 20, 110, 280, 0x8A939C)
    local k = min(1, load_t / 200)
    rect(20, 178, 280, 10, 0x4A4E54)
    rectfill(22, 180, 276 * k, 6, 0xC8191F)
    if load_ready and load_t > 45 then
      if load_t % 40 < 28 then print("A: GO", 20, 200, 0x80FF90) end
    else
      print("LOADING...", 20, 200, 0x8A939C)
    end
    return
  end
  draw_bottom_raw()
end

-- ==========================================================================================
-- OPTIONS (loadout screen): difficulty (Y) and Juggernaut health bars (X). Both are saved.
--   EASY: you take half damage, the infected have less health, the director sends smaller
--   mobs, fewer specials and never an extra Juggernaut.
-- ==========================================================================================
local function opt_load()
  if easy_mode == nil then
    easy_mode = load("easy_mode") == 1
    tank_bars = load("tank_bars_off") ~= 1
  end
end
function diff_k() if easy_mode then return 0.65 else return 1 end end

local update_loadout_raw = update_loadout
function update_loadout()
  opt_load()
  if btnp(KEY_Y) or touch_tap(166, 145, 146, 15) then
    easy_mode = not easy_mode
    save("easy_mode", easy_mode and 1 or 0)
    sfx("menu.wav")
  end
  if btnp(KEY_X) or touch_tap(166, 161, 146, 15) then
    tank_bars = not tank_bars
    save("tank_bars_off", tank_bars and 0 or 1)
    sfx("menu.wav")
  end
  update_loadout_raw()
end

local draw_loadout_bottom_raw = draw_loadout_bottom
function draw_loadout_bottom()
  opt_load()
  draw_loadout_bottom_raw()
  rectfill(164, 144, 156, 33, 0x12161C)
  rectfill(166, 145, 146, 15, easy_mode and 0x2E3A30 or 0x22282E)
  print("Y DIFFICULTY", 170, 149, 0x9AA4AE)
  print(easy_mode and "EASY" or "NORMAL", 262, 149, easy_mode and 0x80FF90 or 0xF0E8D0)
  rectfill(166, 161, 146, 15, tank_bars and 0x2E3A30 or 0x22282E)
  print("X TANK HP BAR", 170, 165, 0x9AA4AE)
  print(tank_bars and "ON" or "OFF", 276, 165, tank_bars and 0x80FF90 or 0xF0E8D0)
end

local damage_player_raw = damage_player
function damage_player(amount)
  if easy_mode then amount = amount * 0.5 end
  damage_player_raw(amount)
end

-- every spawn records its full health (for the Juggernaut bar); EASY trims it
zmax = {}
local spawn_infected_raw = spawn_infected
function spawn_infected(type, x, z, aggro)
  local n0 = len(zombies)
  spawn_infected_raw(type, x, z, aggro)
  if len(zombies) > n0 then
    local zz = zombies[len(zombies) - 1]
    if easy_mode then
      local k = 0.75
      if type == T_JUGGERNAUT then k = 0.6 end
      zz[HP] = flr(zz[HP] * k)
    end
    zmax[zz[ID]] = zz[HP]
  end
end

local spawn_horde_raw = spawn_horde
function spawn_horde(count, cx, cz, min_d, max_d)
  if easy_mode then count = max(2, flr(count * 0.65)) end
  spawn_horde_raw(count, cx, cz, min_d, max_d)
end

local update_ai_director_raw = update_ai_director
function update_ai_director()
  if easy_mode then
    skill = min(skill, 0.35)
    ai_jugg_t = max(ai_jugg_t, 600)      -- the director never adds a Juggernaut on EASY
    if ai_special_t == 1 and rnd(1) < 0.4 then ai_special_t = 600 end
    if ai_mob_t == 1 and rnd(1) < 0.3 then ai_mob_t = 300 end
  end
  update_ai_director_raw()
end

local reset_director_raw2 = reset_director
function reset_director()
  opt_load()
  reset_director_raw2()
  zmax = {}
  biled = {}
  fires = L{}
  if easy_mode then ai_jugg_t = 999999 end
end

-- ==========================================================================================
-- JUGGERNAUT HEALTH BAR (optional): floats over every visible Juggernaut
-- ==========================================================================================
local draw_top_hud_raw = draw_top_hud
function draw_top_hud()
  if tank_bars and app == APP_PLAY and zombies then
    for i = 0, len(zombies) - 1 do
      local z = zombies[i]
      if z[ZT] == T_JUGGERNAUT and z[ST] ~= S_DYING and abs(z[ZY] - py) < 3 then
        local sx, sy, vis = world_to_screen(z[ZX], z[ZY] + 3.2, z[ZZ])
        if vis then
          local full = zmax[z[ID]] or Z_HP[T_JUGGERNAUT]
          local k = clamp(z[HP] / full, 0, 1)
          local col = 0xE03030
          if biled and biled[z[ID]] then col = 0x9AC030 end
          if z[BURN] > 0 then col = 0xFF8020 end
          rectfill(sx - 31, sy - 4, 62, 8, rgba(0, 0, 0, 190))
          rectfill(sx - 30, sy - 3, 60 * k, 6, col)
          print_center("JUGGERNAUT", sx, sy - 9, 0xF2EADA)
        end
      end
    end
  end
  draw_top_hud_raw()
end

-- ==========================================================================================
-- BILE: every infected caught in the splash is drenched (Juggernaut and specials too).
--   Commons hunt the nearest drenched infected on their floor and tear at it.
-- MOLOTOV (new throwable): a pool of fire that ignites anything that walks through it.
-- FIRE SPREADS: a burning infected sets others alight when they crowd against it.
-- ==========================================================================================
TH_MOLO = 3
MOLO_TIME = 480
biled = {}
fires = L{}
local bile_list = {}

function refresh_bile_list()
  bile_list = {}
  for i = 0, len(zombies) - 1 do
    local z = zombies[i]
    local t = biled[z[ID]]
    if t then
      if z[ST] == S_DYING or t <= 0 then biled[z[ID]] = nil
      else
        biled[z[ID]] = t - 1
        bile_list[#bile_list + 1] = z
      end
    end
  end
end

local lured_raw = lured
function lured(lz)
  if lz[ZT] == T_SHAMBLER and #bile_list > 0 and not biled[lz[ID]] then
    local best, bd = nil, 32 * 32
    for _, b in ipairs(bile_list) do
      if abs(b[ZY] - lz[ZY]) < 2.5 then
        local dx, dz = b[ZX] - lz[ZX], b[ZZ] - lz[ZZ]
        local d = dx * dx + dz * dz
        if d < bd then best, bd = b, d end
      end
    end
    if best then
      lu_x, lu_z = best[ZX], best[ZZ]
      lure_id = best[ID]        -- zombie_think claws at lure_id once it reaches it
      return true
    end
  end
  return lured_raw(lz)
end

local land_projectile_raw = land_projectile
function land_projectile(lp)
  if lp[0] == TH_MOLO then
    lp[7] = 1
    sfx("crash.wav")
    sfx("ignite.wav")
    add(fires, L{lp[1], lp[2], lp[3], MOLO_TIME})
    alert_infected(lp[1], lp[3], 12)
    say("Molotov! Let it burn.")
    return
  end
  land_projectile_raw(lp)
  if lp[0] == TH_BILE then
    local n = 0
    for i = 0, len(zombies) - 1 do
      local z = zombies[i]
      if z[ST] ~= S_DYING and abs(z[ZY] - lp[2]) < 2 and dist2d(z[ZX], z[ZZ], lp[1], lp[3]) < 2.6 then
        biled[z[ID]] = BILE_TIME
        n = n + 1
        if z[ZT] == T_JUGGERNAUT then say("Biled the Juggernaut - let the horde have it!") end
      end
    end
  end
end

local update_throwables_raw = update_throwables
function update_throwables()
  refresh_bile_list()
  update_throwables_raw()
  -- fire pools
  for i = len(fires) - 1, 0, -1 do
    local f = fires[i]
    f[3] = f[3] - 1
    if f[3] <= 0 then del(fires, i)
    elseif frame % 10 == 0 then
      local r = 2.4
      if f[3] < 90 then r = 1.6 end
      for j = 0, len(zombies) - 1 do
        local z = zombies[j]
        if z[ST] ~= S_DYING and abs(z[ZY] - f[1]) < 1.5 and dist2d(z[ZX], z[ZZ], f[0], f[2]) < r then ignite(z) end
      end
      if game_state == 0 and frame % 20 == 0 and abs(py - f[1]) < 1.5 and dist2d(px, pz, f[0], f[2]) < r then damage_player(4) end
    end
  end
end

local update_burning_raw = update_burning
function update_burning()
  update_burning_raw()
  if frame % 15 ~= 7 then return end
  -- spreading: anything shoulder to shoulder with a burning infected may catch
  for i = 0, len(zombies) - 1 do
    local a = zombies[i]
    if a[BURN] > 60 and a[ST] ~= S_DYING then
      for j = 0, len(zombies) - 1 do
        local b = zombies[j]
        if j ~= i and b[BURN] <= 0 and b[ST] ~= S_DYING and abs(a[ZY] - b[ZY]) < 1.5 then
          local reach = 1.1
          if a[ZT] == T_JUGGERNAUT or b[ZT] == T_JUGGERNAUT then reach = 1.8 end
          if dist2d(a[ZX], a[ZZ], b[ZX], b[ZZ]) < reach and rnd(1) < 0.55 then
            ignite(b)
            b[BURN] = min(b[BURN], a[BURN] - 30)
          end
        end
      end
    end
  end
end

-- molotov pickups sit beside the incendiary-round boxes
local reset_throwables_raw = reset_throwables
function reset_throwables()
  reset_throwables_raw()
  molo_pickups = L{}
  for i = 0, len(fire_pickups) - 1 do
    local f = fire_pickups[i]
    add(molo_pickups, L{f[0] + 1.1, f[1], 1, f[3]})
  end
  fires = L{}
end

local update_throwable_pickups_raw = update_throwable_pickups
function update_throwable_pickups()
  update_throwable_pickups_raw()
  if not molo_pickups then return end
  for i = 0, len(molo_pickups) - 1 do
    local p = molo_pickups[i]
    if p[2] == 1 and throwable == 0 and dist2d(px, pz, p[0], p[1]) < 1.3 and abs(py - p[3]) < 1.5 then
      p[2] = 0
      throwable = TH_MOLO
      sfx("pickup.wav")
      say("Molotov - press RIGHT to throw.")
    end
  end
end

local draw_throwables_raw = draw_throwables
function draw_throwables()
  -- molotovs in flight are drawn by the stock code as bile jars; hide those and draw bottles
  local hidden = {}
  for i = 0, len(proj) - 1 do
    if proj[i][0] == TH_MOLO then hidden[#hidden + 1] = proj[i] proj[i][2] = proj[i][2] - 1000 end
  end
  draw_throwables_raw()
  for _, p in ipairs(hidden) do
    p[2] = p[2] + 1000
    model_draw("props_molotov.glb", p[1], p[2], p[3], p[9], 0, 0, 1.6)
    billboard("fire.png", p[1], p[2] + 0.35, p[3], 0.35, 0.45)
  end
  local top = floor_of(cam_ty) * FLOOR_H + 1.5
  if molo_pickups then
    for i = 0, len(molo_pickups) - 1 do
      local p = molo_pickups[i]
      if p[2] == 1 and p[3] <= top and dist2d(px, pz, p[0], p[1]) < 22 then
        model_draw("props_molotov.glb", p[0], p[3] + 0.05 + sin(frame * 4) * 0.05, p[1], 0, frame * 2, 0, 1.6)
      end
    end
  end
  for i = 0, len(fires) - 1 do
    local f = fires[i]
    if f[1] <= top + 0.5 then
      local r = 2.4
      if f[3] < 90 then r = 1.6 end
      plane_tex("glow.png", f[0], f[1] + 0.06, f[2], r * 2.2, r * 2.2)
      for k = 0, 6 do
        local a = k * 51 + i * 23
        local rr = r * (0.25 + (k % 3) * 0.3)
        local fl = 0.8 + sin(frame * 23 + k * 70) * 0.2
        billboard("fire.png", f[0] + sin(a) * rr, f[1] + 0.45 * fl, f[2] + cos(a) * rr, 0.8 * fl, 1.1 * fl)
      end
    end
  end
  -- green haze over every drenched infected
  if frame % 10 < 7 then
    for _, z in ipairs(bile_list) do billboard("acid.png", z[ZX], z[ZY] + 1.2, z[ZZ], 1.0, 1.4) end
  end
end

-- inventory slot icon for the molotov
local draw_game_bottom_raw2 = draw_game_bottom
function draw_game_bottom()
  draw_game_bottom_raw2()
  if throwable == TH_MOLO then
    rectfill(119, 125, 50, 24, 0x12161C)
    spr("icon_molotov.png", 120, 127)
    print("RIGHT", 141, 132, 0xC8D0D8)
  end
  if easy_mode then print("EASY", 210, 5, 0x80FF90) end
end

-- ==========================================================================================
-- INFECTED AWARENESS (L4D2-style). The director owns the population; individual commons
-- only know what they can see and hear:
--   * Wanderers stand, shuffle and sway. They notice you up close, or at range only with a
--     clear line of sight, or when gunfire (louder guns carry further) or a shove is near.
--   * Mobs the director sends are told where you are and rush you.
--   * A chaser that loses you (out of sight and range for a while) gives up and wanders.
--   * Anything left far behind and out of view is quietly recycled, and the director keeps a
--     ring of wanderers around you (ahead on the route first) instead of a whole-map swarm.
-- ==========================================================================================
local SEE_NEAR, SEE_FAR = 6.0, 15.0
local GIVE_UP_D = 26
local DESPAWN_D = { [0] = 46, 34 }     -- town / mall
interest = {}                           -- zombie ID -> frames of interest left
local prev_state = {}

coop_guests = 0                         -- human guests in the squad (coop.lua keeps this up to date)
-- the human Carrier nearest to an infected; coop.lua widens this to the whole squad
function nearest_human(z) return px, py, pz end
local nx, ny, nz = 0, 0, 0
local function same_floor(z) return abs(z[ZY] - ny) < 1.8 end
local function can_see(z)
  local dx, dz = nx - z[ZX], nz - z[ZZ]
  local d = sqrt(dx * dx + dz * dz) + 0.001
  local hit = map_raycast(z[ZX], z[ZY] + 1.4, z[ZZ], dx / d, 0, dz / d, d)
  return not hit
end
local function on_screen(z)
  local _, _, vis = world_to_screen(z[ZX], z[ZY] + 1, z[ZZ])
  return vis
end

local spawn_infected_raw2 = spawn_infected
function spawn_infected(type, x, z, aggro)
  local n0 = len(zombies)
  spawn_infected_raw2(type, x, z, aggro)
  if len(zombies) > n0 and aggro then interest[zombies[len(zombies) - 1][ID]] = 900 end
end

local alert_infected_raw = alert_infected
function alert_infected(x, z, radius)
  alert_infected_raw(x, z, radius)
  for i = 0, len(zombies) - 1 do
    local zz = zombies[i]
    if zz[ST] == S_CHASE and dist2d(x, z, zz[ZX], zz[ZZ]) < radius then interest[zz[ID]] = max(interest[zz[ID]] or 0, 600) end
  end
end

-- gunfire carries
local NOISE = {[0] = 18, 22, 15, 11, 14, 5, 4, 4, 5}
local fire_weapon_raw = fire_weapon
function fire_weapon()
  fire_weapon_raw()
  if (frame % 6) == 0 or weapon == 1 then alert_infected(px, pz, NOISE[weapon] or 12) end
end

local update_infected_raw = update_infected
function update_infected()
  if app ~= APP_PLAY then update_infected_raw() return end
  for i = 0, len(zombies) - 1 do prev_state[zombies[i][ID]] = zombies[i][ST] end
  update_infected_raw()
  local far_d = DESPAWN_D[campaign] or 46
  local survival = game_mode == 1
  for i = len(zombies) - 1, 0, -1 do
    local z = zombies[i]
    local id = z[ID]
    nx, ny, nz = nearest_human(z)
    local d = dist2d(nx, nz, z[ZX], z[ZZ])
    if z[ST] ~= S_DYING then
      -- 1) a wanderer the stock AI woke only because the Carrier was within 10 m:
      --    keep it asleep unless it can actually tell he's there
      if prev_state[id] == S_IDLE and z[ST] == S_CHASE and not interest[id] and z[FL] <= 0 then
        local noticed = d < SEE_NEAR or (same_floor(z) and d < SEE_FAR and can_see(z))
        if not noticed then z[ST] = S_IDLE else interest[id] = 600 end
      end
      -- an idle wanderer may spot him from further away with a clear view
      if z[ST] == S_IDLE and (frame + id) % 20 == 0 and d < SEE_FAR and same_floor(z) and can_see(z) then
        z[ST] = S_CHASE
        interest[id] = 600
      end
      -- 2) chasers lose interest when they lose him
      if z[ST] == S_CHASE and z[ZT] == T_SHAMBLER then
        local t = interest[id] or 600
        if d < GIVE_UP_D * 0.6 or ((frame + id) % 15 == 0 and d < GIVE_UP_D and same_floor(z) and can_see(z)) then
          t = 600
        elseif not survival then
          t = t - 1
        end
        interest[id] = t
        if t <= 0 then
          z[ST] = S_IDLE
          z[TM] = irnd(60, 200)
          interest[id] = nil
        end
      end
      -- 3) recycle what's been left far behind, out of view
      if not survival and (frame + id) % 30 == 0 and d > far_d and z[ST] ~= S_PIN and not on_screen(z) then
        if z[ZT] ~= T_JUGGERNAUT or d > far_d + 20 then
          interest[id] = nil
          del(zombies, i)
        end
      end
    else
      interest[id] = nil
    end
  end
  prev_state = {}
  -- 4) keep a ring of wanderers around the Carrier
  if not survival and frame % 45 == 0 and game_state == 0 then
    local near = 0
    for i = 0, len(zombies) - 1 do
      if zombies[i][ZT] == T_SHAMBLER and dist2d(px, pz, zombies[i][ZX], zombies[i][ZZ]) < far_d then near = near + 1 end
    end
    local want = 18
    if campaign == 1 then want = 16 end
    if easy_mode then want = flr(want * 0.7) end
    if ai_phase == AI_RELAX then want = flr(want * 0.6) end
    if near < want and len(zombies) < MAX_INFECTED - 8 then
      local ok
      if campaign == 1 then
        ok = find_spawn_mall()
      else
        -- off-screen, 20-38 m out, mostly ahead toward the objective
        local ox, oz = objective_target()
        local base = atan2(ox - px, oz - pz)
        for t = 0, 11 do
          local a = base + rnd(140) - 70
          if t > 6 or rnd(1) < 0.3 then a = rnd(360) end
          local r = 20 + rnd(18)
          local x, zz = px + sin(a) * r, pz + cos(a) * r
          if abs(x) < 40 and abs(zz) < 40 and open_ground(x, 0, zz) then
            spawn_x, spawn_y, spawn_z = x, 0, zz
            ok = true
            break
          end
        end
      end
      if ok then
        local n = irnd(1, 3)
        for k = 1, n do
          local x, zz = spawn_x + rnd(2) - 1, spawn_z + rnd(2) - 1
          if not open_ground(x, spawn_y, zz) then x, zz = spawn_x, spawn_z end
          spawn_infected(T_SHAMBLER, x, zz, false)
        end
      end
    end
  end
end

local reset_director_raw3 = reset_director
function reset_director()
  interest = {}
  prev_state = {}
  reset_director_raw3()
end

-- the radio is a single tap of A (town and mall)
local update_objectives_raw = update_objectives
function update_objectives()
  update_objectives_raw()
  if not radio_called and prompt and prompt:sub(1, 12) == "Hold A: call" then
    prompt = "A: " .. prompt:sub(9)
    interact_t = 0
    if btnp(KEY_A) then
      sfx("radio.wav")
      start_finale()
      prompt = ""
    end
  end
end

-- ==========================================================================================
-- RADIO: one press of A calls the extraction / convoy (no more holding)
-- ==========================================================================================
local update_objectives_raw = update_objectives
function update_objectives()
  if game_state == 0 and not radio_called and btnp(KEY_A) then
    if campaign == 1 then
      if relays_done >= 3 and p_floor == 0 and dist2d(px, pz, GAL_RADIO_X, GAL_RADIO_Z) < 2.2 then
        sfx("radio.wav")
        start_finale()
      end
    elseif power_on and have_case and dist2d(px, pz, RADIO_X, RADIO_Z) < 1.9 then
      sfx("radio.wav")
      start_finale()
    end
  end
  update_objectives_raw()
  if prompt == "Hold A: call extraction" then prompt = "A: call extraction" end
  if prompt == "Hold A: call the convoy" then prompt = "A: call the convoy" end
end

-- ==========================================================================================
-- JUGGERNAUT: in the campaigns he only comes for the finale (after the radio call).
-- Survival keeps its own Juggernaut clock.
-- ==========================================================================================
local spawn_juggernaut_raw = spawn_juggernaut
function spawn_juggernaut()
  if game_mode == 0 and not radio_called then return end
  spawn_juggernaut_raw()
end
