-- LEFT2EXTRACT - The Carrier: movement, weapons, shove, pickups

function reset_player()
  px = start_x
  py = start_y
  pz = start_z
  if game_mode == 1 and campaign == 0 then
    px = 21.0
    pz = 24.0
  end
  p_floor = 0
  pvy = 0
  hp = 100
  yaw = start_yaw
  aim_yaw = start_yaw
  weapon = primary_w
  mag = L{W_MAG[0], W_MAG[1], W_MAG[2], W_MAG[3], W_MAG[4], 1, 1, 1, 1}
  reserve = L{W_RES[0], W_RES[1], W_RES[2], 0, 0, 0, 0, 0, 0}
  swing_t = 0
  swing_dir = 1
  lock_id = -1
  have_medkit = false
  have_adren = false
  heal_t = 0
  adren_t = 0
  threat_id = -1
  threat_t = 0
  fire_cd = 0
  reload_t = 0
  shove_cd = 0
  shove_anim = 0
  muzzle_t = 0
  hurt_t = 0
  knock_x = 0
  knock_z = 0
  run_t = 0
  moving = false
  firing = false
  pinned = false
  pin_tick = 0
  tracer_t = 0
  tracer = L{0, 0, 0, 0}
  tracer_y = 0
end

function damage_player(amount)
  if bot_tgt >= 0 then
    -- an infected is hitting one of the bots, not you
    bot_damage(bot_tgt, amount)
    return
  end
  if game_state ~= 0 then return end
  hp = hp - amount
  hurt_t = 12
  shake = max(shake, 6)
  if frame % 3 == 0 then sfx("hurt.wav") end
  if hp <= 0 then
    hp = 0
    game_state = 2
    if game_mode == 1 then
      end_survival()
    else
      say("You were overrun.")
    end
  end
end

-- nearest visible infected inside a cone around the aim direction
function find_target(range, cone, ref_yaw)
  t_best = -1
  t_score = 9999
  t_i = 0
  while t_i < len(zombies) do
    t_z = zombies[t_i]
    if t_z[ST] ~= S_DYING and abs(t_z[ZY] - py) < 1.8 then
      t_dx = t_z[ZX] - px
      t_dz = t_z[ZZ] - pz
      t_d = sqrt(t_dx * t_dx + t_dz * t_dz)
      if t_d < range then
        t_ang = abs(wrap180(atan2(t_dx, t_dz) - ref_yaw))
        if t_ang < cone then
          t_s = t_d + t_ang * 0.08
          if t_z[ZT] ~= T_SHAMBLER then t_s = t_s * 0.6 end
          if t_z[ST] == S_PIN or t_z[ST] == S_LEAP then t_s = t_s * 0.3 end
          if t_s < t_score then
            t_score = t_s
            t_best = t_i
          end
        end
      end
    end
    t_i = t_i + 1
  end
  if t_best >= 0 then
    -- check line of sight once for the winner
    t_z = zombies[t_best]
    t_dx = t_z[ZX] - px
    t_dz = t_z[ZZ] - pz
    t_d = sqrt(t_dx * t_dx + t_dz * t_dz) + 0.001
    t_hit, t_hx, t_hy, t_hz, t_hd = map_raycast(px, py + 1.25, pz, t_dx / t_d, 0, t_dz / t_d, t_d)
    if t_hit and t_hd < t_d - 0.6 then return -1 end
  end
  return t_best
end

function alert_infected(x, z, radius)
  al_i = 0
  while al_i < len(zombies) do
    al_z = zombies[al_i]
    if al_z[ST] == S_IDLE and dist2d(x, z, al_z[ZX], al_z[ZZ]) < radius then al_z[ST] = S_CHASE end
    al_i = al_i + 1
  end
end

-- a bullet travels from the player along a_yaw; walls and cars stop it.
-- Returns the distance it travelled.
function bullet_trace(a_yaw, range)
  bt_dx = sin(a_yaw)
  bt_dz = cos(a_yaw)
  bt_hit, bt_hx, bt_hy, bt_hz, bt_d = map_raycast(px, py + 1.25, pz, bt_dx, 0, bt_dz, range)
  if bt_hit then
    -- did we just put a round into a parked car (or a shop window with an alarm)?
    bt_i = 0
    while bt_i < len(cars) do
      if campaign == 1 then
        -- galleria: only a round that actually hits the red alarm box on the shop front
        if car_alarm[bt_i] == 0 and dist2d(bt_hx, bt_hz, cars[bt_i][0], cars[bt_i][1]) < 1.0 and abs(bt_hy - cars[bt_i][2] - 1.5) < 0.9 then trigger_alarm(bt_i) end
      elseif car_alarm[bt_i] == 0 and dist2d(bt_hx, bt_hz, cars[bt_i][0], cars[bt_i][1]) < 2.6 and abs(bt_hy - cars[bt_i][2] - 1) < 2 then
        trigger_alarm(bt_i)
      end
      bt_i = bt_i + 1
    end
    return bt_d
  end
  return range
end

-- pose of the upper body (lean in degrees, bob in metres) - shared with draw_trooper
function carrier_pose()
  cpo_lean = 2.29
  cpo_bob = 0
  if shove_anim > 0 then
    cpo_lean = 16.04
  elseif moving and heal_t <= 0 then
    cpo_lean = 9.17
    cpo_bob = 0.0424
  end
end

-- world position of the current gun's muzzle (mz_x, mz_y, mz_z)
function calc_muzzle()
  carrier_pose()
  cm_t = W_MZ[weapon]
  cm_f = cm_t[1] * sin(cpo_lean) + cm_t[2] * cos(cpo_lean)
  cm_h = cm_t[1] * cos(cpo_lean) - cm_t[2] * sin(cpo_lean) + 0.95 + cpo_bob
  mz_x = px + sin(aim_yaw) * cm_f + cos(aim_yaw) * cm_t[0]
  mz_z = pz + cos(aim_yaw) * cm_f - sin(aim_yaw) * cm_t[0]
  mz_y = py + cm_h
end

function set_tracer(a_yaw, length)
  calc_muzzle()
  st_l = max(length, 1.2)
  tracer = L{mz_x, mz_z, px + sin(a_yaw) * st_l, pz + cos(a_yaw) * st_l}
  tracer_y = mz_y
  tracer_t = 3
end

-- melee: one swing hits every infected inside the weapon's arc (shown by the swoosh)
function do_melee()
  dm_w = weapon
  fire_cd = W_CD[dm_w]
  if adren_t > 0 then fire_cd = flr(fire_cd * 0.7) end
  swing_t = 12
  swing_dir = -swing_dir
  sfx("swoosh.wav")
  dm_hits = 0
  dm_i = 0
  while dm_i < len(zombies) do
    dm_z = zombies[dm_i]
    if dm_z[ST] ~= S_DYING and abs(dm_z[ZY] - py) < 1.8 then
      dm_dx = dm_z[ZX] - px
      dm_dz = dm_z[ZZ] - pz
      dm_d = sqrt(dm_dx * dm_dx + dm_dz * dm_dz)
      if dm_d < W_RANGE[dm_w] + Z_RADIUS[dm_z[ZT]] and abs(wrap180(atan2(dm_dx, dm_dz) - yaw)) < W_ARC[dm_w] / 2 + 8 then
        dm_dmg = W_DMG[dm_w]
        if dm_z[ZT] == T_JUGGERNAUT then dm_dmg = dm_dmg * 0.5 end
        damage_zombie(dm_z, dm_dmg, yaw, W_PUSH[dm_w])
        if dm_z[ST] ~= S_DYING and dm_z[ZT] ~= T_JUGGERNAUT and (dm_w == 5 or dm_w == 6) then
          dm_z[ST] = S_STAGGER
          dm_z[TM] = 30
        end
        add_blood(dm_z[ZX], dm_z[ZY], dm_z[ZZ])
        dm_hits = dm_hits + 1
      end
    end
    dm_i = dm_i + 1
  end
  if dm_hits > 0 then
    sfx(W_SFX[dm_w])
    shake = max(shake, 3 + min(dm_hits, 4))
  end
end

function fire_weapon()
  f_w = weapon
  if f_w >= 5 then
    do_melee()
    return
  end
  if mag[f_w] <= 0 then
    start_reload()
    return
  end
  mag[f_w] = mag[f_w] - 1
  fire_cd = W_CD[f_w]
  f_fire = fire_rounds > 0 and f_w < 3
  muzzle_t = 3
  sfx(W_SFX[f_w])
  alert_infected(px, pz, 20)
  if f_w == 1 then
    -- shotgun: everything in a tight cone takes pellets, nearer = more pellets
    f_wall = bullet_trace(aim_yaw, W_RANGE[1])
    f_hits = 0
    f_i = 0
    while f_i < len(zombies) and f_hits < 5 do
      f_z = zombies[f_i]
      if f_z[ST] ~= S_DYING and abs(f_z[ZY] - py) < 1.8 then
        f_dx = f_z[ZX] - px
        f_dz = f_z[ZZ] - pz
        f_d = sqrt(f_dx * f_dx + f_dz * f_dz)
        if f_d < min(f_wall + 0.5, W_RANGE[1]) and abs(wrap180(atan2(f_dx, f_dz) - aim_yaw)) < 16 + 12 / max(f_d, 1) then
          damage_zombie(f_z, W_DMG[1] * (6 - f_d * 0.4), aim_yaw, 0.18)
          if fire_rounds > 0 then ignite(f_z) end
          f_hits = f_hits + 1
        end
      end
      f_i = f_i + 1
    end
    set_tracer(aim_yaw, min(f_wall, W_RANGE[1]))
    if f_fire then fire_rounds = fire_rounds - 1 end
    return
  end
  if f_fire then fire_rounds = fire_rounds - 1 end
  f_wall = bullet_trace(aim_yaw, W_RANGE[f_w])
  f_t = find_target(min(f_wall + 0.5, W_RANGE[f_w]), 6, aim_yaw)
  if f_t >= 0 then
    f_z = zombies[f_t]
    f_d = dist2d(px, pz, f_z[ZX], f_z[ZZ])
    if rnd(1) < 0.97 - f_d * 0.012 then
      f_dmg = W_DMG[f_w]
      if f_z[ZT] == T_SHAMBLER and rnd(1) < 0.1 then f_dmg = f_dmg * 3 end
      damage_zombie(f_z, f_dmg, aim_yaw, 0.04)
      if f_fire then ignite(f_z) end
    end
    set_tracer(aim_yaw, f_d)
  else
    set_tracer(aim_yaw, f_wall)
  end
end

function start_reload()
  if reload_t > 0 or weapon >= 5 then return end
  if mag[weapon] >= W_MAG[weapon] then return end
  if weapon < 3 and reserve[weapon] <= 0 then return end
  reload_t = W_RELOAD[weapon]
  sfx("reload.wav")
end

function finish_reload()
  if weapon >= 3 then
    mag[weapon] = W_MAG[weapon]
    return
  end
  fr_need = W_MAG[weapon] - mag[weapon]
  if fr_need > reserve[weapon] then fr_need = reserve[weapon] end
  mag[weapon] = mag[weapon] + fr_need
  reserve[weapon] = reserve[weapon] - fr_need
end

function do_shove()
  shove_cd = 40
  shove_anim = 14
  sfx("shove.wav")
  if bots_on then bot_shove_free() end
  if pinned then
    pinned = false
    sv_i = 0
    while sv_i < len(zombies) do
      sv_z = zombies[sv_i]
      if sv_z[ST] == S_PIN then
        sv_z[ST] = S_STAGGER
        sv_z[TM] = 100
        sv_z[CD] = 240
        sv_z[VX] = sin(yaw) * 0.35
        sv_z[VZ] = cos(yaw) * 0.35
      end
      sv_i = sv_i + 1
    end
    say("Shook it off!")
  end
  sh_i = 0
  while sh_i < len(zombies) do
    sh_z = zombies[sh_i]
    if sh_z[ST] ~= S_DYING and abs(sh_z[ZY] - py) < 1.8 then
      sh_dx = sh_z[ZX] - px
      sh_dz = sh_z[ZZ] - pz
      sh_d = sqrt(sh_dx * sh_dx + sh_dz * sh_dz)
      if sh_d < 2.1 and abs(wrap180(atan2(sh_dx, sh_dz) - yaw)) < 75 then
        if sh_z[ZT] == T_JUGGERNAUT then
          damage_zombie(sh_z, 10, yaw, 0)
        else
          sh_z[VX] = sh_dx / (sh_d + 0.01) * 0.3
          sh_z[VZ] = sh_dz / (sh_d + 0.01) * 0.3
          sh_z[ST] = S_STAGGER
          sh_z[TM] = 50
          damage_zombie(sh_z, 10, yaw, 0)
        end
      end
    end
    sh_i = sh_i + 1
  end
end

function update_pickups()
  pk_i = 0
  while pk_i < len(ammo_crates) do
    pk_c = ammo_crates[pk_i]
    if pk_c[2] > 0 then pk_c[2] = pk_c[2] - 1 end
    if pk_c[2] <= 0 and dist2d(px, pz, pk_c[0], pk_c[1]) < 1.3 and abs(py - pk_c[3]) < 1.5 then
      if reserve[0] < W_RES[0] or reserve[1] < W_RES[1] or reserve[2] < W_RES[2] then
        reserve[0] = W_RES[0]
        reserve[1] = W_RES[1]
        reserve[2] = W_RES[2]
        pk_c[2] = 1800
        if game_mode == 1 then pk_c[2] = 900 end
        sfx("pickup.wav")
        say("Ammo restocked.")
      end
    end
    pk_i = pk_i + 1
  end
  pk_i = 0
  while pk_i < len(medkits) do
    pk_m = medkits[pk_i]
    if pk_m[2] == 1 and not have_medkit and dist2d(px, pz, pk_m[0], pk_m[1]) < 1.3 and abs(py - pk_m[3]) < 1.5 then
      have_medkit = true
      pk_m[2] = 0
      sfx("pickup.wav")
      say("Got a medkit - hold DOWN to heal.")
    end
    pk_i = pk_i + 1
  end
  pk_i = 0
  while pk_i < len(adren_pickups) do
    pk_a = adren_pickups[pk_i]
    if pk_a[2] == 1 and not have_adren and dist2d(px, pz, pk_a[0], pk_a[1]) < 1.3 and abs(py - pk_a[3]) < 1.5 then
      have_adren = true
      pk_a[2] = 0
      sfx("pickup.wav")
      say("Got adrenaline - press UP to inject.")
    end
    pk_i = pk_i + 1
  end
end

function update_player()
  p_floor = floor_of(py)
  if fire_cd > 0 then fire_cd = fire_cd - 1 end
  if shove_cd > 0 then shove_cd = shove_cd - 1 end
  if shove_anim > 0 then shove_anim = shove_anim - 1 end
  if muzzle_t > 0 then muzzle_t = muzzle_t - 1 end
  if swing_t > 0 then swing_t = swing_t - 1 end
  if hurt_t > 0 then hurt_t = hurt_t - 1 end
  if tracer_t > 0 then tracer_t = tracer_t - 1 end
  if threat_t > 0 then threat_t = threat_t - 1 end
  if adren_t > 0 then adren_t = adren_t - 1 end
  if reload_t > 0 then
    reload_t = reload_t - 1
    if adren_t > 0 then reload_t = reload_t - 1 end      -- adrenaline: double-speed reloads
    if reload_t <= 0 then
      reload_t = 0
      finish_reload()
    end
  end

  -- adrenaline shot (D-Pad UP)
  if btnp(KEY_UP) and have_adren then
    have_adren = false
    adren_t = ADREN_TIME
    sfx("inject.wav")
    say("Adrenaline! Faster moving, reloads and healing.")
  end

  if btnp(KEY_B) and shove_cd <= 0 then do_shove() end

  -- pinned by a Leaper: can't move or shoot, only shove
  if pinned then
    pin_tick = pin_tick + 1
    if pin_tick % 24 == 0 then damage_player(6) end
    return
  end

  -- medkit (hold D-Pad DOWN): you can't move or shoot while patching up
  if have_medkit and hp < 100 and btn(KEY_DOWN) then
    heal_t = heal_t + 1
    if adren_t > 0 then heal_t = heal_t + 1 end           -- adrenaline: double-speed healing
    if heal_t % 40 == 1 then sfx("bandage.wav") end
    reload_t = 0
    moving = false
    firing = false
    if heal_t >= HEAL_TIME then
      hp = min(100, hp + flr((100 - hp) * 0.8))
      have_medkit = false
      heal_t = 0
      sfx("objective.wav")
      say("Patched up.")
    end
    pvy = pvy - 0.02
    px, py, pz, p_ground, p_wall, p_ceil = map_collide(px, py, pz, knock_x, pvy, knock_z, 0.32, 1.6)
    if p_ground then pvy = 0 end
    update_pickups()
    return
  end
  heal_t = 0

  if btnp(KEY_Y) then
    if weapon == primary_w then weapon = secondary_w else weapon = primary_w end
    reload_t = 0
  end
  if btnp(KEY_X) then start_reload() end

  -- movement in screen space (isometric)
  p_sx = stick_x()
  p_sy = stick_y()
  p_mx = ISO_RX * p_sx + ISO_UX * p_sy
  p_mz = ISO_RZ * p_sx + ISO_UZ * p_sy
  p_mag = sqrt(p_mx * p_mx + p_mz * p_mz)
  if p_mag > 1 then
    p_mx = p_mx / p_mag
    p_mz = p_mz / p_mag
    p_mag = 1
  end
  moving = p_mag > 0.15
  firing = btn(KEY_R)
  p_speed = 0.1
  if firing then p_speed = 0.075 end
  if reload_t > 0 then p_speed = p_speed * 0.85 end
  if adren_t > 0 then p_speed = p_speed * 1.4 end          -- adrenaline: you move faster too

  -- L: auto lock-on to the horde. Holds the nearest threat and re-acquires
  -- the next one as soon as it drops.
  p_lock = -1
  if btn(KEY_L) then
    p_lock = find_by_id(lock_id)
    if p_lock >= 0 then
      p_lz = zombies[p_lock]
      if p_lz[ST] == S_DYING or dist2d(px, pz, p_lz[ZX], p_lz[ZZ]) > W_RANGE[weapon] + 4 or abs(p_lz[ZY] - py) > 1.8 then p_lock = -1 end
    end
    if p_lock < 0 then
      p_lock = find_target(W_RANGE[weapon] + 2, 181, yaw)
      if p_lock >= 0 then
        lock_id = zombies[p_lock][ID]
        sfx("menu.wav")
      else
        lock_id = -1
      end
    end
  else
    lock_id = -1
  end

  -- facing: the Carrier always faces where he is shooting
  p_t = -1
  if p_lock >= 0 then
    p_t = p_lock
  elseif firing then
    p_t = find_target(max(W_RANGE[weapon], 3.5), 40, yaw)
    -- nothing ahead? snap to anything clawing at you from the side or behind
    if p_t < 0 then p_t = find_target(5.0, 181, yaw) end
  end
  -- keep facing the threat: whatever you're shooting, else whatever just hit you
  if p_t >= 0 then
    threat_id = zombies[p_t][ID]
    threat_t = 150
  elseif threat_t > 0 then
    p_t = find_by_id(threat_id)
    if p_t >= 0 then
      p_tz = zombies[p_t]
      if p_tz[ST] == S_DYING or dist2d(px, pz, p_tz[ZX], p_tz[ZZ]) > 14 or abs(p_tz[ZY] - py) > 1.8 then p_t = -1 end
    end
    if p_t < 0 then threat_t = 0 end
  end
  if p_t >= 0 then
    -- snap: the Carrier faces the exact line he is shooting along
    p_tz = zombies[p_t]
    yaw = wrap180(atan2(p_tz[ZX] - px, p_tz[ZZ] - pz))
  elseif moving and not firing then
    yaw = turn_toward(yaw, atan2(p_mx, p_mz), 14)
  end
  cstick_aim()
  aim_yaw = yaw
  if firing then
    if fire_cd <= 0 and reload_t <= 0 then
      if mag[weapon] > 0 then
        fire_weapon()
      else
        if weapon < 3 and reserve[weapon] <= 0 then
          weapon = secondary_w
          reload_t = 0
          say("Dry - switching to " .. W_NAME[weapon])
        else
          start_reload()
        end
      end
    end
  end

  knock_x = knock_x * 0.85
  knock_z = knock_z * 0.85
  pvy = pvy - 0.02
  px, py, pz, p_ground, p_wall, p_ceil = map_collide(px, py, pz, p_mx * p_speed + knock_x, pvy, p_mz * p_speed + knock_z, 0.32, 1.6)
  if p_ground then pvy = 0 end
  if moving then run_t = run_t + p_mag * 0.045 end
  update_pickups()
end

function find_by_id(fid)
  if fid < 0 then return -1 end
  fb_i = 0
  while fb_i < len(zombies) do
    if zombies[fb_i][ID] == fid then return fb_i end
    fb_i = fb_i + 1
  end
  return -1
end
