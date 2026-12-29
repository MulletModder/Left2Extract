-- LEFT2EXTRACT - the infected: shamblers, Leaper, Bloater, Screamer, Juggernaut

function spawn_infected(type, x, z, aggro)
  if len(zombies) >= MAX_INFECTED and type == T_SHAMBLER then return end
  si_state = S_IDLE
  if aggro then si_state = S_CHASE end
  si_speed = Z_SPEED[type]
  if type == T_SHAMBLER then si_speed = si_speed * (0.8 + rnd(0.5)) end
  next_zid = next_zid + 1
  add(zombies, L{type, x, z, Z_HP[type], si_state, irnd(30, 160), rnd(360), rnd(40), 0, 0, 0, 0, si_speed, 0, 0, next_zid, 0, 0, 0, 0, x, z, 1.0, CLIMB_TIME, spawn_y + 0.05, 0, 0, -1})
  if type == T_LEAPER then sfx("leaper.wav") end
  if type == T_JUGGERNAUT then
    sfx("roar.wav")
    shake = 10
    say("A JUGGERNAUT is coming!")
  end
end

function damage_zombie(dz_z, amount, from_yaw, push)
  if dz_z[ST] == S_DYING then return end
  dz_z[HP] = dz_z[HP] - amount
  dz_z[FL] = 4
  if dz_z[ZT] ~= T_JUGGERNAUT then
    dz_z[VX] = dz_z[VX] + sin(from_yaw) * push
    dz_z[VZ] = dz_z[VZ] + cos(from_yaw) * push
  end
  if dz_z[ST] == S_IDLE then dz_z[ST] = S_CHASE end
  if dz_z[HP] <= 0 then kill_zombie(dz_z) end
end

function kill_zombie(kz_z)
  if kz_z[ST] == S_PIN then
    if kz_z[TG] >= 0 and kz_z[TG] < len(bots) then
      bots[kz_z[TG]][B_PIN] = 0
    else
      pinned = false
    end
  end
  if kz_z[ZT] == T_SCREAMER and kz_z[ST] == S_SCREAM then say("Scream cut short.") end
  kz_z[ST] = S_DYING
  kz_z[TM] = 45
  kills = kills + 1
  add_blood(kz_z[ZX], kz_z[ZY], kz_z[ZZ])
  if kz_z[ZT] == T_BLOATER then bloater_burst(kz_z[ZX], kz_z[ZY], kz_z[ZZ]) end
  if kz_z[ZT] == T_JUGGERNAUT then
    say("Juggernaut down!")
    shake = 8
  end
end

function add_blood(x, y, z)
  if len(blood) >= 28 then del(blood, 0) end
  ab_y = floor_of(y) * FLOOR_H
  if campaign ~= 1 then ab_y = 0 end
  add(blood, L{x + rnd(0.6) - 0.3, z + rnd(0.6) - 0.3, 0.8 + rnd(0.8), ab_y})
end

function bloater_burst(x, y, z)
  sfx("burst.wav")
  bb_y = floor_of(y) * FLOOR_H
  if campaign ~= 1 then bb_y = 0 end
  add(acid, L{x, z, 360, bb_y})
  if dist2d(px, pz, x, z) < 2.6 and abs(py - bb_y) < 1.6 then damage_player(16) end
  bot_area_damage(x, bb_y, z, 2.6, 16)
end

function update_acid()
  ac_i = len(acid) - 1
  while ac_i >= 0 do
    ac_a = acid[ac_i]
    ac_a[2] = ac_a[2] - 1
    if frame % 20 == 0 and dist2d(px, pz, ac_a[0], ac_a[1]) < 2.4 and abs(py - ac_a[3]) < 1.6 then damage_player(4) end
    if ac_a[2] <= 0 then del(acid, ac_i) end
    ac_i = ac_i - 1
  end
  rg_i = len(rings) - 1
  while rg_i >= 0 do
    rings[rg_i][2] = rings[rg_i][2] - 1
    if rings[rg_i][2] <= 0 then del(rings, rg_i) end
    rg_i = rg_i - 1
  end
end

function zombie_think(zm, zidx)
  z_type = zm[ZT]
  if zm[FL] > 0 then zm[FL] = zm[FL] - 1 end
  if zm[CD] > 0 then zm[CD] = zm[CD] - 1 end
  if zm[BURN] > 0 then zm[BURN] = zm[BURN] - 1 end
  zm[TM] = zm[TM] - 1
  z_dx = px - zm[ZX]
  z_dz = pz - zm[ZZ]
  z_d = sqrt(z_dx * z_dx + z_dz * z_dz) + 0.001
  z_same = abs(zm[ZY] - py) < 1.6
  -- steer toward the player, or toward an escalator / shop doorway on the way
  nav_target(zm, zidx)
  z_tx = nav_x - zm[ZX]
  z_tz = nav_z - zm[ZZ]
  z_td = sqrt(z_tx * z_tx + z_tz * z_tz) + 0.001
  z_nx = z_tx / z_td
  z_nz = z_tz / z_td
  z_mx = 0
  z_mz = 0
  z_st = zm[ST]
  z_reach = Z_RADIUS[z_type] + 0.75

  if z_st ~= S_CLIMB and z_st ~= S_PIN and z_st ~= S_STAGGER and lured(zm) then
    -- a pipe bomb's beeping or a bile splash: commons ignore the player and mob it
    zm[ST] = S_CHASE
    z_lx = lu_x - zm[ZX]
    z_lz = lu_z - zm[ZZ]
    z_ld = sqrt(z_lx * z_lx + z_lz * z_lz) + 0.001
    if z_ld > 0.9 then
      z_mx = z_lx / z_ld * zm[SP] * 1.4
      z_mz = z_lz / z_ld * zm[SP] * 1.4
    else
      zm[YW] = zm[YW] + 9
      zm[AN] = zm[AN] + 2
      -- clawing at the biled zombie
      if lure_id >= 0 and (frame + zidx) % 20 == 0 then
        zl_i = find_by_id(lure_id)
        if zl_i >= 0 then damage_zombie(zombies[zl_i], 9, 0, 0) end
      end
    end
  elseif z_st == S_IDLE then
    if zm[TM] <= 0 then
      zm[YW] = rnd(360)
      zm[TM] = irnd(90, 220)
    end
    z_mx = sin(zm[YW]) * 0.012
    z_mz = cos(zm[YW]) * 0.012
    if z_d < 10 then zm[ST] = S_CHASE end

  elseif z_st == S_CHASE then
    z_ax = z_nx
    z_az = z_nz
    if zm[DT] > 0 then
      -- sliding around an obstacle
      zm[DT] = zm[DT] - 1
      z_c = cos(zm[DA])
      z_s = sin(zm[DA])
      z_ax = z_nx * z_c - z_nz * z_s
      z_az = z_nx * z_s + z_nz * z_c
    end
    z_mx = z_ax * zm[SP]
    z_mz = z_az * zm[SP]
    if zm[BURN] > 0 and z_type == T_SHAMBLER then
      z_mx = z_mx * 1.5
      z_mz = z_mz * 1.5
    end
    -- stuck behind something low (fence, railing, barricade)? climb over it
    if (zidx + frame) % 30 == 0 then
      -- progress = how much closer to the player it got since the last check
      z_gain = dist2d(zm[SX], zm[SZ], nav_x, nav_z) - z_td
      zm[SX] = zm[ZX]
      zm[SZ] = zm[ZZ]
      if z_gain < 0.5 and z_td > 2.0 and on_escalator(zm[ZX], zm[ZY], zm[ZZ]) < 0 then
        if try_vault(zm, z_nx, z_nz) then return end
        -- can't climb it: go round, picking the most open direction near the goal
        if zm[DT] <= 0 and on_escalator(zm[ZX], zm[ZY], zm[ZZ]) < 0 then pick_detour(zm, z_nx, z_nz) end
      end
    end
    if z_type == T_SCREAMER then
      -- keeps its distance and screams for the horde
      if z_d < 9 then
        z_mx = -z_mx
        z_mz = -z_mz
      elseif z_d < 13 then
        z_mx = 0
        z_mz = 0
      end
      if zm[CD] <= 0 and z_d < 20 then
        zm[ST] = S_SCREAM
        zm[TM] = 120
        sfx("scream.wav")
      end
    end
    if z_type == T_LEAPER and z_d < 8 and z_same and zm[CD] <= 0 then
      zm[ST] = S_CROUCH
      zm[TM] = 30
      sfx("leaper.wav")
    elseif z_type == T_BLOATER and z_d < 1.6 and z_same then
      zm[HP] = 0
      kill_zombie(zm)
      return
    elseif z_type == T_JUGGERNAUT and z_d < 2.4 and z_same and zm[CD] <= 0 then
      zm[ST] = S_SLAM
      zm[TM] = 36
    elseif z_type ~= T_SCREAMER and z_type ~= T_JUGGERNAUT and z_d < z_reach and z_same and zm[CD] <= 0 then
      zm[ST] = S_SWING
      zm[TM] = 20
    end

  elseif z_st == S_SWING then
    if zm[TM] <= 0 then
      if z_d < z_reach + 0.5 and z_same then
        threat_id = zm[ID]
        threat_t = 150
        damage_player(8)
      end
      zm[CD] = 50
      zm[ST] = S_CHASE
    end

  elseif z_st == S_STAGGER then
    if zm[TM] <= 0 then zm[ST] = S_CHASE end

  elseif z_st == S_CROUCH then
    zm[YW] = atan2(z_nx, z_nz)
    if zm[TM] <= 0 then
      zm[ST] = S_LEAP
      zm[TM] = 28
      zm[VX] = z_nx * 0.32
      zm[VZ] = z_nz * 0.32
    end

  elseif z_st == S_LEAP then
    if z_d < 0.9 and z_same and not pinned and game_state == 0 then
      zm[ST] = S_PIN
      zm[VX] = 0
      zm[VZ] = 0
      pinned = true
      pin_tick = 0
      damage_player(10)
      say("PINNED! Mash B to shove it off!")
    elseif zm[TM] <= 0 then
      zm[ST] = S_CHASE
      zm[CD] = 150
    end

  elseif z_st == S_PIN then
    zm[ZX] = px + sin(yaw) * 0.5
    zm[ZZ] = pz + cos(yaw) * 0.5
    zm[ZY] = py
    zm[YW] = wrap180(yaw + 180)
    if not pinned then
      zm[ST] = S_STAGGER
      zm[TM] = 60
    end
    return

  elseif z_st == S_CLIMB then
    -- climbing: scramble up, over the top, drop down the far side
    climb_pose(zm)
    zm[ZX] = zm[CX] + (zm[KX] - zm[CX]) * cp_h
    zm[ZZ] = zm[CZ] + (zm[KZ] - zm[CZ]) * cp_h
    if zm[TM] <= 0 then
      zm[ST] = S_CHASE
      zm[DT] = 0
      zm[ZVY] = -0.02          -- let gravity take it (drops off balconies)
    end
    return

  elseif z_st == S_SCREAM then
    if zm[TM] <= 0 then
      say("A Screamer called the horde!")
      spawn_horde(12, zm[ZX], zm[ZZ], 6, 14)
      zm[CD] = 900
      zm[ST] = S_CHASE
    end

  elseif z_st == S_SLAM then
    zm[YW] = turn_toward(zm[YW], atan2(z_nx, z_nz), 6)
    if zm[TM] <= 0 then
      sfx("slam.wav")
      shake = 12
      add(rings, L{zm[ZX], zm[ZZ], 24, zm[ZY]})   -- shockwave ring effect
      if z_d < 3.2 and z_same then
        threat_id = zm[ID]
        threat_t = 150
        damage_player(36)
        knock_x = z_nx * 0.4
        knock_z = z_nz * 0.4
        if pinned then pinned = false end
      end
      zm[CD] = 80
      zm[ST] = S_CHASE
    end
  end

  -- facing + walk animation
  if z_mx ~= 0 or z_mz ~= 0 then
    zm[YW] = turn_toward(zm[YW], atan2(z_mx, z_mz), 10)
    zm[AN] = zm[AN] + 1
  end

  -- knockback decay, then move against the town geometry
  zm[VX] = zm[VX] * 0.86
  zm[VZ] = zm[VZ] * 0.86
  z_vx = z_mx + zm[VX]
  z_vz = z_mz + zm[VZ]
  z_onr = -1
  if campaign == 1 and (z_vx ~= 0 or z_vz ~= 0) then z_onr = on_escalator(zm[ZX], zm[ZY], zm[ZZ]) end
  if z_onr >= 0 then
    -- riding an escalator: follow the ramp directly (cheap and never snags)
    z_es = esc[z_onr]
    zm[ZX] = clamp(zm[ZX] + z_vx, z_es[0] - 0.55, z_es[0] + 0.55)
    zm[ZZ] = zm[ZZ] + z_vz
    z_rt = clamp((zm[ZZ] - z_es[1]) / (z_es[2] - z_es[1]), 0, 1)
    zm[ZY] = (z_es[3] + z_rt) * FLOOR_H + 0.02
    zm[ZVY] = 0
    zm[DT] = 0
  elseif z_vx ~= 0 or z_vz ~= 0 or zm[ZVY] ~= 0 then
    if len(zombies) <= 18 or (zidx + frame) % 2 == 0 then
      z_k = 1
      if len(zombies) > 18 then z_k = 2 end
      zm[ZVY] = max(-0.5, zm[ZVY] - 0.02 * z_k)
      z_nx2, z_ny, z_nz2, z_g, z_w, z_cl = map_collide(zm[ZX], zm[ZY], zm[ZZ], z_vx * z_k, zm[ZVY] * z_k, z_vz * z_k, Z_RADIUS[z_type], Z_HEIGHT[z_type])
      zm[ZX] = z_nx2
      zm[ZY] = z_ny
      zm[ZZ] = z_nz2
      if z_g then zm[ZVY] = 0 end
      if zm[ZY] < -6 then
        -- fell out of the world: put it back on the ground
        zm[ZY] = 0.05
        zm[ZVY] = 0
      end
      if z_w and zm[ST] == S_CHASE and zm[DT] <= 0 then
        zm[DT] = 40
        zm[DA] = 70
        if (zidx % 2) == 0 then zm[DA] = -70 end
      end
    end
  end

  -- keep a little space from the next infected in the list (cheap separation)
  if zidx + 1 < len(zombies) then
    z_o = zombies[zidx + 1]
    z_sx = zm[ZX] - z_o[ZX]
    z_sz = zm[ZZ] - z_o[ZZ]
    z_sd = sqrt(z_sx * z_sx + z_sz * z_sz)
    z_rr = Z_RADIUS[z_type] + Z_RADIUS[z_o[ZT]]
    if z_sd < z_rr and z_sd > 0.01 and abs(zm[ZY] - z_o[ZY]) < 1.5 then
      z_push = (z_rr - z_sd) * 0.5
      zm[ZX] = zm[ZX] + z_sx / z_sd * z_push
      zm[ZZ] = zm[ZZ] + z_sz / z_sd * z_push
    end
  end
  -- don't walk through the player
  z_min = Z_RADIUS[z_type] + 0.32
  if z_d < z_min and z_same and zm[ST] ~= S_PIN then
    zm[ZX] = px - z_nx * z_min
    zm[ZZ] = pz - z_nz * z_min
  end
end

function update_infected()
  ui_i = len(zombies) - 1
  while ui_i >= 0 do
    ui_z = zombies[ui_i]
    if ui_z[ST] == S_DYING then
      ui_z[TM] = ui_z[TM] - 1
      if ui_z[TM] <= 0 then del(zombies, ui_i) end
    elseif ui_z[ST] == S_IDLE and (frame + ui_z[ID]) % 4 ~= 0 and abs(ui_z[ZX] - px) + abs(ui_z[ZZ] - pz) > 26 then
      -- far-off sleepers only think every 4th frame (cheap AI level of detail)
      ui_z[TM] = ui_z[TM] - 1
    elseif bots_on then
      bot_zombie_think(ui_z, ui_i)
    else
      zombie_think(ui_z, ui_i)
    end
    ui_i = ui_i - 1
  end
  -- ambient groans
  if frame % 150 == 0 and len(zombies) > 0 then
    if rnd(1) < 0.5 then sfx("groan1.wav") else sfx("groan2.wav") end
  end
end

function count_type(type)
  ct_n = 0
  ct_i = 0
  while ct_i < len(zombies) do
    if zombies[ct_i][ZT] == type and zombies[ct_i][ST] ~= S_DYING then ct_n = ct_n + 1 end
    ct_i = ct_i + 1
  end
  return ct_n
end

-- Infected climb fences and walls of any height up to ~3.5 m, as long as they
-- are thin (a fence or wall, not a house or a car). The obstacle is measured by
-- dropping rays onto it from above, which also catches thin railings.
function try_vault(tv_z, dx, dz)
  tv_l = sqrt(dx * dx + dz * dz)
  if tv_l < 0.001 then return false end
  dx = dx / tv_l
  dz = dz / tv_l
  tv_r = Z_RADIUS[tv_z[ZT]]
  tv_by = tv_z[ZY]
  if campaign == 1 then
    -- a shop wall runs right up to the slab above: can't climb that
    if probe_move(tv_z[ZX], tv_by + 2.3, tv_z[ZZ], dx, dz, tv_r + 1.0, 0.2) < tv_r + 0.8 then return false end
  end
  tv_top = 0
  tv_first = -1
  tv_last = -1
  tv_done = false
  tv_k = 0
  while tv_k < 18 and not tv_done do
    tv_s = tv_r + 0.05 + tv_k * 0.1
    tv_h, tv_ax, tv_ay, tv_az, tv_d = map_raycast(tv_z[ZX] + dx * tv_s, tv_by + vault_ray, tv_z[ZZ] + dz * tv_s, 0, -1, 0, vault_ray + 0.5)
    if tv_h and tv_ay > tv_by + 0.3 then
      if tv_first < 0 then tv_first = tv_s end
      tv_last = tv_s
      tv_top = max(tv_top, tv_ay - tv_by)
    elseif tv_first >= 0 then
      tv_done = true
    end
    tv_k = tv_k + 1
  end
  if tv_first < 0 then
    -- nothing measurable (a very thin railing): treat it as a low fence
    tv_top = 1.0
    tv_first = tv_r + 0.3
    tv_last = tv_r + 0.4
  end
  if tv_last - tv_first > 1.0 then return false end     -- deep: a building, a car, a counter
  if tv_top > 3.6 then return false end                 -- too tall (trees, roofs)
  tv_land = tv_last + tv_r + 0.6
  tv_tx = tv_z[ZX] + dx * tv_land
  tv_tz = tv_z[ZZ] + dz * tv_land
  if not open_ground(tv_tx, tv_by, tv_tz) then
    -- galleria: over the balcony rail and down to the storey below?
    if campaign ~= 1 or floor_of(tv_by) <= p_floor then return false end
    tv_gh, tv_gx, tv_gy, tv_gz, tv_gd = map_raycast(tv_tx, tv_by + 0.5, tv_tz, 0, -1, 0, 12)
    if not tv_gh or tv_gy > tv_by - 2 or abs(tv_gy - p_floor * FLOOR_H) > 1.0 then return false end
  end
  tv_z[CX] = tv_z[ZX]
  tv_z[CZ] = tv_z[ZZ]
  tv_z[KX] = tv_tx
  tv_z[KZ] = tv_tz
  tv_z[CH] = tv_top
  tv_z[CT] = CLIMB_TIME
  if tv_top > 1.3 then tv_z[CT] = 24 + flr(tv_top * 26) end
  tv_z[ST] = S_CLIMB
  tv_z[TM] = tv_z[CT]
  tv_z[YW] = atan2(dx, dz)
  return true
end

-- galleria navigation: where should this infected walk right now?
function nav_target(nz, nidx)
  nav_target_raw(nz, nidx)
  if campaign ~= 1 then return end
  -- upstairs the atrium is a hole ringed by railings: walk round it, not into it
  if nz[ZY] > 3.5 and on_escalator(nz[ZX], nz[ZY], nz[ZZ]) < 0 and crosses_atrium(nz[ZX], nz[ZZ], nav_x, nav_z) then
    na_best = 99999
    na_bx = nav_x
    na_bz = nav_z
    na_i = 0
    while na_i < 4 do
      na_cx = 9.3
      na_cz = 12.3
      if na_i % 2 == 1 then na_cx = -9.3 end
      if na_i >= 2 then na_cz = -12.3 end
      na_d = dist2d(nz[ZX], nz[ZZ], na_cx, na_cz) + dist2d(na_cx, na_cz, nav_x, nav_z)
      if na_d < na_best and dist2d(nz[ZX], nz[ZZ], na_cx, na_cz) > 1.0 and not crosses_atrium(nz[ZX], nz[ZZ], na_cx, na_cz) then
        na_best = na_d
        na_bx = na_cx
        na_bz = na_cz
      end
      na_i = na_i + 1
    end
    nav_x = na_bx
    nav_z = na_bz
  end
end

-- does the straight walk from (ax, az) to (bx, bz) pass over the atrium hole?
function crosses_atrium(ax, az, bx, bz)
  ca_k = 1
  while ca_k < 10 do
    ca_x = ax + (bx - ax) * ca_k / 10
    ca_z = az + (bz - az) * ca_k / 10
    if abs(ca_x) < 7.15 and abs(ca_z) < 10.15 then return true end
    ca_k = ca_k + 1
  end
  return false
end

-- Sets nav_x, nav_z: the player, or an escalator / shop doorway on the way.
function nav_target_raw(nz, nidx)
  nav_x = px
  nav_z = pz
  if campaign ~= 1 then return end
  nt_y = nz[ZY]
  nt_f = floor_of(nt_y)
  -- riding an escalator: carry on to whichever end leads to the player
  nt_e = on_escalator(nz[ZX], nt_y, nz[ZZ])
  if nt_e >= 0 then
    nt_es = esc[nt_e]
    nt_dz = 1
    if nt_es[2] < nt_es[1] then nt_dz = -1 end
    nav_x = nt_es[0]
    if p_floor > nt_es[3] then nav_z = nt_es[2] + nt_dz * 1.6 else nav_z = nt_es[1] - nt_dz * 1.6 end
    return
  end
  nt_zr = in_ring(nz[ZX], nz[ZZ], nt_f)
  if nt_f ~= p_floor then
    -- right above the player? half of them go over the balcony rail instead
    if nt_f > p_floor and p_floor == 0 and nidx % 2 == 0 and nt_zr and dist2d(nz[ZX], nz[ZZ], px, pz) < 9 then return end
    if not nt_zr then
      door_exit(nz)
      return
    end
    nt_k = nt_f
    if nt_f > p_floor then nt_k = nt_f - 1 end
    nt_i = 0
    while nt_i < len(esc) do
      nt_es = esc[nt_i]
      if nt_es[3] == nt_k then
        nt_dz = 1
        if nt_es[2] < nt_es[1] then nt_dz = -1 end
        nav_x = nt_es[0]
        -- head for the near end; once there, step on and head for the far end
        if nt_f < p_floor then
          nav_z = nt_es[1] - nt_dz * 1.6
          if dist2d(nz[ZX], nz[ZZ], nav_x, nav_z) < 2.0 then nav_z = nt_es[2] + nt_dz * 1.6 end
        else
          nav_z = nt_es[2] + nt_dz * 1.6
          if dist2d(nz[ZX], nz[ZZ], nav_x, nav_z) < 2.0 then nav_z = nt_es[1] - nt_dz * 1.6 end
        end
      end
      nt_i = nt_i + 1
    end
    return
  end
  -- same storey: use the shop doorways
  nt_pr = in_ring(px, pz, p_floor)
  if nt_zr and not nt_pr then
    nt_d = nearest_door(px, pz, p_floor)
    door_points(nt_d)
    if dist2d(nz[ZX], nz[ZZ], dr_rx, dr_rz) < 1.4 or dist2d(nz[ZX], nz[ZZ], dr_sx, dr_sz) < 2.0 then
      nav_x = dr_sx
      nav_z = dr_sz
    else
      nav_x = dr_rx
      nav_z = dr_rz
    end
  elseif not nt_zr then
    -- in a shop: leave unless the player is in this very shop
    if nt_pr or nearest_door(nz[ZX], nz[ZZ], nt_f) ~= nearest_door(px, pz, p_floor) then door_exit(nz) end
  end
end

function door_exit(dz_z)
  de_d = nearest_door(dz_z[ZX], dz_z[ZZ], floor_of(dz_z[ZY]))
  door_points(de_d)
  if dist2d(dz_z[ZX], dz_z[ZZ], dr_sx, dr_sz) < 1.4 or dist2d(dz_z[ZX], dz_z[ZZ], dr_rx, dr_rz) < 2.0 then
    nav_x = dr_rx
    nav_z = dr_rz
  else
    nav_x = dr_sx
    nav_z = dr_sz
  end
end

function nearest_door(x, z, f)
  nd_best = 0
  nd_bd = 9999
  nd_i = 0
  while nd_i < len(doors) do
    if doors[nd_i][2] ~= 3 or f > 0 then
      nd_d = dist2d(x, z, doors[nd_i][0], doors[nd_i][1])
      if nd_d < nd_bd then
        nd_bd = nd_d
        nd_best = nd_i
      end
    end
    nd_i = nd_i + 1
  end
  return nd_best
end

-- the walkway-side (dr_rx, dr_rz) and shop-side (dr_sx, dr_sz) points of a doorway
function door_points(i)
  dp_d = doors[i]
  dr_rx = dp_d[0]
  dr_rz = dp_d[1]
  dr_sx = dp_d[0]
  dr_sz = dp_d[1]
  if dp_d[2] == 0 then
    dr_rx = -11.6
    dr_sx = -14.4
  elseif dp_d[2] == 1 then
    dr_rx = 11.6
    dr_sx = 14.4
  elseif dp_d[2] == 2 then
    dr_rz = -14.6
    dr_sz = -17.4
  else
    dr_rz = 14.6
    dr_sz = 17.4
  end
end

-- where a climbing infected is: sets cp_y (height) and cp_h (0..1 across)
function climb_pose(cz)
  cp_k = 1 - max(0, cz[TM]) / cz[CT]
  cp_top = cz[CH]
  if cp_top <= 1.3 then
    cp_y = sin(cp_k * 180) * cp_top
    cp_h = cp_k
  elseif cp_k < 0.55 then
    cp_y = cp_top * (cp_k / 0.55)
    cp_h = 0.12 * (cp_k / 0.55)
  elseif cp_k < 0.7 then
    cp_y = cp_top + 0.1
    cp_h = 0.12 + 0.6 * ((cp_k - 0.55) / 0.15)
  else
    cp_f = 1 - (cp_k - 0.7) / 0.3
    cp_y = (cp_top + 0.1) * cp_f * cp_f
    cp_h = 0.72 + 0.28 * (1 - cp_f)
  end
end

-- stuck against something it can't climb: probe a fan of directions and slide
-- off along the first one that is open (preferring those nearest the goal)
function pick_detour(pd_z, dx, dz)
  pd_flip = 1
  if (pd_z[ID] + flr(frame / 120)) % 2 == 0 then pd_flip = -1 end
  pd_angles = L{55, -55, 100, -100, 145, -145}
  pd_i = 0
  while pd_i < 6 do
    pd_a = pd_angles[pd_i] * pd_flip
    pd_c = cos(pd_a)
    pd_s = sin(pd_a)
    pd_rx = dx * pd_c - dz * pd_s
    pd_rz = dx * pd_s + dz * pd_c
    if probe_move(pd_z[ZX], pd_z[ZY] + 0.05, pd_z[ZZ], pd_rx, pd_rz, 1.4, Z_RADIUS[pd_z[ZT]]) > 1.1 then
      pd_z[DT] = 50
      pd_z[DA] = pd_a
      return
    end
    pd_i = pd_i + 1
  end
  pd_z[DT] = 40
  pd_z[DA] = 180
end
