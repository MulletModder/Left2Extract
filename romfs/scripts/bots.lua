-- LEFT2EXTRACT - bot Carriers (toggle 0-3 in the barracks).
-- Bots follow you, shoot whatever is closest (Leapers on a teammate first), heal themselves
-- once, and can be pinned or put down. The infected hunt whichever Carrier is nearest.

-- bot record fields
B_X = 0
B_Y = 1
B_Z = 2
B_YAW = 3
B_W = 4
B_HP = 5
B_ALIVE = 6
B_PIN = 7
B_MV = 8
B_RUN = 9
B_CD = 10
B_TT = 11
B_AX = 12
B_AY = 13
B_AZ = 14
B_BX = 15
B_BZ = 16
B_TGT = 17
B_STUCK = 18
B_HEAL = 19
B_KIT = 20
B_VY = 21
B_LOST = 22
B_SLOT = 23
B_PINT = 24

function bots_init()
  bot_count = 0
  if save_exists("bot_count") then bot_count = load("bot_count") end
  bots = L{}
  bots_on = false
  bot_tgt = -1
end

function bot_color(i)
  if i == 0 then return 0x80FF90 end
  if i == 1 then return 0xFFD040 end
  return 0xFF80C0
end

function reset_bots()
  bots = L{}
  rb_i = 0
  while rb_i < bot_count do
    rb_a = start_yaw + 150 + rb_i * 30
    rb_x = px + sin(rb_a) * 1.6
    rb_z = pz + cos(rb_a) * 1.6
    if not open_ground(rb_x, py, rb_z) then
      rb_x = px
      rb_z = pz
    end
    rb_w = (primary_w + 1 + rb_i) % 3
    add(bots, L{rb_x, py, rb_z, start_yaw, rb_w, 100, 1, 0, 0, 0, irnd(0, 20), 0, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, rb_i, 0})
    rb_i = rb_i + 1
  end
  bots_on = len(bots) > 0
  bot_tgt = -1
end

function bots_alive()
  ba_n = 0
  ba_i = 0
  while ba_i < len(bots) do
    if bots[ba_i][B_ALIVE] == 1 then ba_n = ba_n + 1 end
    ba_i = ba_i + 1
  end
  return ba_n
end

function bot_damage(i, amount)
  bd = bots[i]
  if bd[B_ALIVE] ~= 1 or game_state == 1 then return end
  bd[B_HP] = bd[B_HP] - amount * 0.8
  if bd[B_HP] <= 0 then
    bd[B_HP] = 0
    bd[B_ALIVE] = 0
    bd[B_PIN] = 0
    say("BOT-" .. (i + 2) .. " IS DOWN")
  end
end

-- splash damage (bloater acid burst) reaches bots too
function bot_area_damage(x, y, z, r, amount)
  bad_i = 0
  while bad_i < len(bots) do
    bad = bots[bad_i]
    if bad[B_ALIVE] == 1 and dist2d(bad[B_X], bad[B_Z], x, z) < r and abs(bad[B_Y] - y) < 1.6 then bot_damage(bad_i, amount) end
    bad_i = bad_i + 1
  end
end

-- ---------------------------------------------------------------- the infected pick a Carrier
function bot_swap_in(i)
  bs_px = px
  bs_py = py
  bs_pz = pz
  bs_pf = p_floor
  bs_yaw = yaw
  bs_pin = pinned
  bs_kx = knock_x
  bs_kz = knock_z
  bs_thr = threat_id
  bs_tht = threat_t
  bs_hp = hp
  bs_gs = game_state
  bs_b = bots[i]
  px = bs_b[B_X]
  py = bs_b[B_Y]
  pz = bs_b[B_Z]
  p_floor = floor_of(py)
  yaw = bs_b[B_YAW]
  pinned = bs_b[B_PIN] == 1
  hp = bs_b[B_HP]
  game_state = 0
  bot_tgt = i
end

function bot_swap_out()
  bot_tgt = -1
  px = bs_px
  py = bs_py
  pz = bs_pz
  p_floor = bs_pf
  yaw = bs_yaw
  pinned = bs_pin
  knock_x = bs_kx
  knock_z = bs_kz
  threat_id = bs_thr
  threat_t = bs_tht
  hp = bs_hp
  game_state = bs_gs
end

function bot_zombie_think(nz, ni)
  if nz[ST] ~= S_PIN and (frame + nz[ID]) % 15 == 0 then
    bzt_best = -1
    bzt_bd = 99999
    if game_state == 0 then bzt_bd = dist2d(px, pz, nz[ZX], nz[ZZ]) + abs(py - nz[ZY]) * 4 end
    bzt_i = 0
    while bzt_i < len(bots) do
      bzt = bots[bzt_i]
      if bzt[B_ALIVE] == 1 then
        bzt_d = dist2d(bzt[B_X], bzt[B_Z], nz[ZX], nz[ZZ]) + abs(bzt[B_Y] - nz[ZY]) * 4 + 1.5
        if bzt_d < bzt_bd then
          bzt_bd = bzt_d
          bzt_best = bzt_i
        end
      end
      bzt_i = bzt_i + 1
    end
    nz[TG] = bzt_best
  end
  if nz[TG] < 0 or nz[TG] >= len(bots) then
    zombie_think(nz, ni)
    return
  end
  if bots[nz[TG]][B_ALIVE] ~= 1 then
    nz[TG] = -1
    zombie_think(nz, ni)
    return
  end
  bzt_slot = nz[TG]
  bot_swap_in(bzt_slot)
  zombie_think(nz, ni)
  bzt_pin = pinned
  bot_swap_out()
  bots[bzt_slot][B_PIN] = b2i(bzt_pin)
end

function b2i(b)
  if b then return 1 end
  return 0
end

-- ---------------------------------------------------------------- bot brains
function bot_pick_target(b)
  bpt_best = -1
  bpt_bs = 99999
  bpt_r = W_RANGE[b[B_W]] + 1
  bpt_i = 0
  while bpt_i < len(zombies) do
    bpt_z = zombies[bpt_i]
    if bpt_z[ST] ~= S_DYING and abs(bpt_z[ZY] - b[B_Y]) < 1.8 then
      bpt_d = dist2d(b[B_X], b[B_Z], bpt_z[ZX], bpt_z[ZZ])
      if bpt_d < bpt_r then
        bpt_s = bpt_d
        if bpt_z[ST] == S_PIN then bpt_s = bpt_s - 20 end           -- save whoever is pinned
        if bpt_z[ST] == S_IDLE then bpt_s = bpt_s + 8 end           -- let sleepers lie
        if bpt_z[ZT] ~= T_SHAMBLER then bpt_s = bpt_s - 3 end
        if bpt_s < bpt_bs then
          bpt_bs = bpt_s
          bpt_best = bpt_i
        end
      end
    end
    bpt_i = bpt_i + 1
  end
  if bpt_best < 0 then return -1 end
  bpt_z = zombies[bpt_best]
  bpt_dx = bpt_z[ZX] - b[B_X]
  bpt_dz = bpt_z[ZZ] - b[B_Z]
  bpt_d = sqrt(bpt_dx * bpt_dx + bpt_dz * bpt_dz) + 0.001
  bpt_hit, bpt_hx, bpt_hy, bpt_hz, bpt_hd = map_raycast(b[B_X], b[B_Y] + 1.25, b[B_Z], bpt_dx / bpt_d, 0, bpt_dz / bpt_d, bpt_d)
  if bpt_hit and bpt_hd < bpt_d - 0.6 then return -1 end
  return bpt_z[ID]
end

function bot_muzzle(b)
  bm_lean = 2.29
  bm_bob = 0
  if b[B_MV] == 1 then
    bm_lean = 9.17
    bm_bob = 0.0424
  end
  bm_t = W_MZ[b[B_W]]
  bm_f = bm_t[1] * sin(bm_lean) + bm_t[2] * cos(bm_lean)
  bm_h = bm_t[1] * cos(bm_lean) - bm_t[2] * sin(bm_lean) + 0.95 + bm_bob
  b[B_AX] = b[B_X] + sin(b[B_YAW]) * bm_f + cos(b[B_YAW]) * bm_t[0]
  b[B_AZ] = b[B_Z] + cos(b[B_YAW]) * bm_f - sin(b[B_YAW]) * bm_t[0]
  b[B_AY] = b[B_Y] + bm_h
end

function bot_shoot(b, z)
  bs_w = b[B_W]
  b[B_CD] = flr(W_CD[bs_w] * 1.4) + irnd(0, 6)
  bs_d = dist2d(b[B_X], b[B_Z], z[ZX], z[ZZ])
  bs_dmg = W_DMG[bs_w]
  if bs_w == 1 then bs_dmg = W_DMG[1] * max(1, 6 - bs_d * 0.5) end
  if rnd(1) < 0.85 then damage_zombie(z, bs_dmg, b[B_YAW], 0.08) end
  bot_muzzle(b)
  b[B_BX] = z[ZX]
  b[B_BZ] = z[ZZ]
  b[B_TT] = 3
  if dist2d(px, pz, b[B_X], b[B_Z]) < 18 and (frame + b[B_SLOT]) % 2 == 0 then sfx(W_SFX[bs_w]) end
end

function update_bots()
  if not bots_on or game_state == 1 then return end
  ub_i = 0
  while ub_i < len(bots) do
    ub = bots[ub_i]
    if ub[B_TT] > 0 then ub[B_TT] = ub[B_TT] - 1 end
    if ub[B_ALIVE] == 1 then update_one_bot(ub, ub_i) end
    ub_i = ub_i + 1
  end
end

function update_one_bot(b, i)
  b[B_MV] = 0
  if b[B_CD] > 0 then b[B_CD] = b[B_CD] - 1 end
  if b[B_PIN] == 1 then
    -- pinned: helpless until someone shoots or shoves the Leaper off
    b[B_PINT] = b[B_PINT] + 1
    if b[B_PINT] % 24 == 0 then bot_damage(i, 6) end
    if b[B_PINT] % 90 == 1 then say("BOT-" .. (i + 2) .. " IS PINNED!") end
    return
  end
  b[B_PINT] = 0
  -- patch up once when badly hurt and nothing is in its face
  if b[B_HEAL] > 0 then
    b[B_HEAL] = b[B_HEAL] - 1
    if b[B_HEAL] == 0 then b[B_HP] = min(100, b[B_HP] + 70) end
    return
  end
  if b[B_HP] < 40 and b[B_KIT] == 1 and b[B_TGT] < 0 then
    b[B_KIT] = 0
    b[B_HEAL] = 150
    return
  end
  -- targets (re-picked a few times a second)
  if (frame + i * 3) % 6 == 0 then b[B_TGT] = bot_pick_target(b) end
  uob_t = -1
  if b[B_TGT] >= 0 then
    uob_t = find_by_id(b[B_TGT])
    if uob_t >= 0 and zombies[uob_t][ST] == S_DYING then uob_t = -1 end
  end
  -- follow the player: hold a spot just behind and to the side
  uob_a = yaw + 180 + (i - 1) * 55
  uob_gx = px + sin(uob_a) * 2.0
  uob_gz = pz + cos(uob_a) * 2.0
  uob_dp = dist2d(b[B_X], b[B_Z], px, pz)
  uob_dx = uob_gx - b[B_X]
  uob_dz = uob_gz - b[B_Z]
  uob_d = sqrt(uob_dx * uob_dx + uob_dz * uob_dz) + 0.001
  uob_mx = 0
  uob_mz = 0
  if uob_d > 1.0 and game_state == 0 then
    uob_sp = 0.085
    if uob_dp > 6 then uob_sp = 0.11 end
    if uob_t >= 0 and uob_dp < 5 then uob_sp = 0.05 end
    uob_mx = uob_dx / uob_d * uob_sp
    uob_mz = uob_dz / uob_d * uob_sp
    b[B_MV] = 1
    b[B_RUN] = b[B_RUN] + uob_sp * 0.45
  end
  b[B_VY] = b[B_VY] - 0.02
  uob_ox = b[B_X]
  uob_oz = b[B_Z]
  b[B_X], b[B_Y], b[B_Z], uob_g, uob_w, uob_c = map_collide(b[B_X], b[B_Y], b[B_Z], uob_mx, b[B_VY], uob_mz, 0.32, 1.6)
  if uob_g then b[B_VY] = 0 end
  -- stuck, lost or on another storey for too long: catch up out of sight, like L4D bots
  if b[B_MV] == 1 and abs(b[B_X] - uob_ox) + abs(b[B_Z] - uob_oz) < 0.01 then b[B_STUCK] = b[B_STUCK] + 1 else b[B_STUCK] = max(0, b[B_STUCK] - 2) end
  if floor_of(b[B_Y]) ~= p_floor or uob_dp > 9 then b[B_LOST] = b[B_LOST] + 1 else b[B_LOST] = 0 end
  if b[B_STUCK] > 90 or b[B_LOST] > 240 or uob_dp > 22 or b[B_Y] < -5 then bot_catch_up(b) end
  -- face and shoot the target, else face where it's going
  if uob_t >= 0 then
    uob_z = zombies[uob_t]
    b[B_YAW] = wrap180(atan2(uob_z[ZX] - b[B_X], uob_z[ZZ] - b[B_Z]))
    if b[B_CD] <= 0 then bot_shoot(b, uob_z) end
  elseif b[B_MV] == 1 then
    b[B_YAW] = turn_toward(b[B_YAW], atan2(uob_mx, uob_mz), 12)
  end
end

function bot_catch_up(b)
  bcu_k = 0
  bcu_done = false
  while bcu_k < 6 and not bcu_done do
    bcu_a = yaw + 180 + bcu_k * 60
    bcu_x = px + sin(bcu_a) * 1.5
    bcu_z = pz + cos(bcu_a) * 1.5
    if open_ground(bcu_x, py, bcu_z) then
      b[B_X] = bcu_x
      b[B_Z] = bcu_z
      bcu_done = true
    end
    bcu_k = bcu_k + 1
  end
  if not bcu_done then
    b[B_X] = px
    b[B_Z] = pz
  end
  b[B_Y] = py + 0.05
  b[B_VY] = 0
  b[B_STUCK] = 0
  b[B_LOST] = 0
end

-- the player shoving next to a pinned bot knocks the Leaper off it
function bot_shove_free()
  bsf_i = 0
  while bsf_i < len(zombies) do
    bsf_z = zombies[bsf_i]
    if bsf_z[ST] == S_PIN and bsf_z[TG] >= 0 and bsf_z[TG] < len(bots) and dist2d(px, pz, bsf_z[ZX], bsf_z[ZZ]) < 2.3 then
      bots[bsf_z[TG]][B_PIN] = 0
      bsf_z[ST] = S_STAGGER
      bsf_z[TM] = 100
      bsf_z[CD] = 240
      say("Got it off BOT-" .. (bsf_z[TG] + 2) .. "!")
    end
    bsf_i = bsf_i + 1
  end
end

-- ---------------------------------------------------------------- drawing
function draw_bots()
  if game_state == 1 then return end
  db_i = 0
  while db_i < len(bots) do
    dbb = bots[db_i]
    if dbb[B_Y] <= dw_top and abs(dbb[B_X] - cam_tx) < 22 and abs(dbb[B_Z] - cam_tz) < 22 then
      dbb_x = dbb[B_X]
      dbb_y = dbb[B_Y]
      dbb_z = dbb[B_Z]
      dbb_yaw = dbb[B_YAW]
      plane_tex("shadow.png", dbb_x, dbb_y + 0.05, dbb_z, 1.0, 1.0)
      if dbb[B_ALIVE] == 0 then
        model_draw("carrier_idle.glb", dbb_x, dbb_y + 0.15, dbb_z, -85, dbb_yaw, 0, 1.0)
      else
        dbb_lean = 2.29
        dbb_bob = 0
        if dbb[B_MV] == 1 and dbb[B_HEAL] == 0 then
          dbb_lean = 9.17
          dbb_bob = 0.0424
          dbb_f = flr(dbb[B_RUN] * 4) % 4
          if dbb_f == 0 then model_draw("carrier_run0.glb", dbb_x, dbb_y, dbb_z, 0, dbb_yaw, 0, 1.0)
          elseif dbb_f == 1 then model_draw("carrier_run1.glb", dbb_x, dbb_y, dbb_z, 0, dbb_yaw, 0, 1.0)
          elseif dbb_f == 2 then model_draw("carrier_run2.glb", dbb_x, dbb_y, dbb_z, 0, dbb_yaw, 0, 1.0)
          else model_draw("carrier_run3.glb", dbb_x, dbb_y, dbb_z, 0, dbb_yaw, 0, 1.0) end
        else
          model_draw("carrier_idle.glb", dbb_x, dbb_y, dbb_z, 0, dbb_yaw, 0, 1.0)
        end
        model_draw(W_ARMS[dbb[B_W]], dbb_x, dbb_y + 0.95 + dbb_bob, dbb_z, dbb_lean, dbb_yaw, 0, 1.0)
        if dbb[B_TT] > 1 then billboard("muzzle.png", dbb[B_AX] + sin(dbb_yaw) * 0.12, dbb[B_AY], dbb[B_AZ] + cos(dbb_yaw) * 0.12, 0.7, 0.7, frame * 37) end
      end
    end
    db_i = db_i + 1
  end
end

function draw_bots_overlay()
  if game_state == 1 then return end
  dbo_i = 0
  while dbo_i < len(bots) do
    dbo = bots[dbo_i]
    if dbo[B_TT] > 0 then
      dbo_ax, dbo_ay, dbo_av = world_to_screen(dbo[B_AX], dbo[B_AY], dbo[B_AZ])
      dbo_bx, dbo_by, dbo_bv = world_to_screen(dbo[B_BX], dbo[B_AY] - 0.12, dbo[B_BZ])
      if dbo_av and dbo_bv then line(dbo_ax, dbo_ay, dbo_bx, dbo_by, rgba(255, 230, 150, 200)) end
    end
    if dbo[B_Y] <= floor_of(cam_ty) * FLOOR_H + 1.5 then
      dbo_sx, dbo_sy, dbo_sv = world_to_screen(dbo[B_X], dbo[B_Y] + 2.2, dbo[B_Z])
      if dbo_sv and dbo_sx > 0 and dbo_sx < 400 and dbo_sy > 0 and dbo_sy < 240 then
        dbo_t = "BOT-" .. (dbo_i + 2)
        if dbo[B_PIN] == 1 and frame % 20 < 12 then dbo_t = "HELP!" end
        print_center(dbo_t, dbo_sx, dbo_sy - 8, bot_color(dbo_i))
        if dbo[B_ALIVE] == 1 then
          rectfill(dbo_sx - 12, dbo_sy + 2, 24, 3, rgba(0, 0, 0, 160))
          rectfill(dbo_sx - 12, dbo_sy + 2, 24 * dbo[B_HP] / 100, 3, bot_color(dbo_i))
        end
      end
    end
    -- squad list (bottom-left of the feed)
    dbo_y = 196 - dbo_i * 11
    circfill(12, dbo_y + 3, 3, bot_color(dbo_i))
    dbo_s = "BOT-" .. (dbo_i + 2) .. "  " .. flr(dbo[B_HP])
    if dbo[B_ALIVE] == 0 then dbo_s = "BOT-" .. (dbo_i + 2) .. "  DOWN" end
    if dbo[B_PIN] == 1 then dbo_s = "BOT-" .. (dbo_i + 2) .. "  PINNED" end
    print(dbo_s, 19, dbo_y, bot_color(dbo_i))
    dbo_i = dbo_i + 1
  end
end

function bot_draw_radar()
  bdr_i = 0
  while bdr_i < len(bots) do
    bdr = bots[bdr_i]
    if bdr[B_ALIVE] == 1 then
      bdr_x, bdr_y, bdr_v = radar_point(bdr[B_X], bdr[B_Z])
      if bdr_v then
        if abs(bdr[B_Y] - py) > 2.5 then circ(bdr_x, bdr_y, 3, bot_color(bdr_i)) else circfill(bdr_x, bdr_y, 3, bot_color(bdr_i)) end
      end
    end
    bdr_i = bdr_i + 1
  end
end
