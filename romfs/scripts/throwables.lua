-- LEFT2EXTRACT - pipe bombs, bile jars, incendiary rounds and the galleria armoury
--   RIGHT (D-pad): throw the pipe bomb / bile jar you're carrying
--   Pipe bomb: beeps for 4 s, every common infected in range chases the noise, then it blows.
--   Bile jar: the common infected mob wherever it smashes for 10 s - hit a zombie with it and
--             the horde tears that one apart.
--   Incendiary rounds: your primary sets what it hits on fire.

BURN = 26          -- infected field: frames left on fire
TH_PIPE = 1
TH_BILE = 2
PIPE_FUSE = 240
BILE_TIME = 600

function reset_throwables()
  throwable = 0
  fire_rounds = 0
  proj = L{}
  bile_splats = L{}
  lure_t = 0
  lure_kind = 0
  lure_x = 0
  lure_y = 0
  lure_z = 0
  lure_id = -1
  if campaign == 1 then
    -- [x, z, available, y]
    pipe_pickups = L{L{14.6, 9.0, 1, 0.0}, L{-5.5, -12.5, 1, 9.0}, L{2.5, 12.6, 1, 4.5}}
    bile_pickups = L{L{6.0, 12.5, 1, 4.5}, L{-11.0, 17.5, 1, 0.0}, L{12.0, -12.6, 1, 9.0}}
    fire_pickups = L{L{21.0, 10.0, 1, 0.0}, L{-5.0, 12.4, 1, 4.5}, L{-9.6, 4.0, 1, 9.0}}
    -- armoury racks: [x, z, y, weapon]
    racks = L{L{15.5, 1.3, 0.0, 0}, L{17.5, 1.3, 0.0, 1}, L{19.5, 1.3, 0.0, 2}}
  else
    pipe_pickups = L{L{-22.5, 27.5, 1, 0.0}, L{10.0, -10.0, 1, 0.0}, L{-12.0, 8.0, 1, 0.0}}
    bile_pickups = L{L{24.0, -18.0, 1, 0.0}, L{-18.0, -12.0, 1, 0.0}}
    fire_pickups = L{L{-20.5, 26.5, 1, 0.0}, L{18.0, 20.5, 1, 0.0}}
    racks = L{}
  end
end

-- walk over a throwable to pick it up (one at a time, like L4D); A at a rack or ammo pack
function update_throwable_pickups()
  ut_i = 0
  while ut_i < len(pipe_pickups) do
    ut_p = pipe_pickups[ut_i]
    if ut_p[2] == 1 and throwable == 0 and dist2d(px, pz, ut_p[0], ut_p[1]) < 1.3 and abs(py - ut_p[3]) < 1.5 then
      ut_p[2] = 0
      throwable = TH_PIPE
      sfx("pickup.wav")
      say("Pipe bomb - press RIGHT to throw.")
    end
    ut_i = ut_i + 1
  end
  ut_i = 0
  while ut_i < len(bile_pickups) do
    ut_p = bile_pickups[ut_i]
    if ut_p[2] == 1 and throwable == 0 and dist2d(px, pz, ut_p[0], ut_p[1]) < 1.3 and abs(py - ut_p[3]) < 1.5 then
      ut_p[2] = 0
      throwable = TH_BILE
      sfx("pickup.wav")
      say("Bile jar - press RIGHT to throw.")
    end
    ut_i = ut_i + 1
  end
  ut_i = 0
  while ut_i < len(fire_pickups) do
    ut_p = fire_pickups[ut_i]
    if ut_p[2] == 1 and dist2d(px, pz, ut_p[0], ut_p[1]) < 1.4 and abs(py - ut_p[3]) < 1.5 then
      if prompt == "" then prompt = "A: load incendiary rounds" end
      if btnp(KEY_A) then
        ut_p[2] = 0
        fire_rounds = W_MAG[primary_w] * 2
        sfx("reload.wav")
        say("Incendiary rounds loaded.")
      end
    end
    ut_i = ut_i + 1
  end
  ut_i = 0
  while ut_i < len(racks) do
    ut_r = racks[ut_i]
    if dist2d(px, pz, ut_r[0], ut_r[1]) < 1.1 and abs(py - ut_r[2]) < 1.5 then
      if prompt == "" then prompt = "A: take the " .. W_NAME[ut_r[3]] .. " (full ammo)" end
      if btnp(KEY_A) then
        primary_w = ut_r[3]
        weapon = primary_w
        mag[primary_w] = W_MAG[primary_w]
        reserve[primary_w] = W_RES[primary_w]
        reload_t = 0
        sfx("reload.wav")
        say("Took the " .. W_NAME[primary_w] .. ".")
      end
    end
    ut_i = ut_i + 1
  end
end

function throw_item()
  if throwable == 0 then return end
  -- aim: the locked target if there is one, otherwise ~9 m ahead
  tw_tx = px + sin(yaw) * 9
  tw_tz = pz + cos(yaw) * 9
  tw_ty = py
  tw_l = find_by_id(lock_id)
  if tw_l >= 0 then
    tw_tx = zombies[tw_l][ZX]
    tw_tz = zombies[tw_l][ZZ]
    tw_ty = zombies[tw_l][ZY]
  end
  tw_d = dist2d(px, pz, tw_tx, tw_tz)
  if tw_d > 12 then
    tw_tx = px + (tw_tx - px) / tw_d * 12
    tw_tz = pz + (tw_tz - pz) / tw_d * 12
  end
  tw_T = 34
  tw_y0 = py + 1.4
  tw_vy = (tw_ty - tw_y0 + 0.5 * 0.012 * tw_T * tw_T) / tw_T
  -- [kind, x, y, z, vx, vy, vz, state(0 flying, 1 landed), timer, spin]
  tw_p = L{throwable, px + sin(yaw) * 0.5, tw_y0, pz + cos(yaw) * 0.5, (tw_tx - px) / tw_T, tw_vy, (tw_tz - pz) / tw_T, 0, 0, 0}
  add(proj, tw_p)
  throwable = 0
  sfx("throw.wav")
  shove_anim = 10
end

function update_throwables()
  if btnp(KEY_RIGHT) and game_state == 0 and not pinned and heal_t == 0 then throw_item() end
  up_i = len(proj) - 1
  while up_i >= 0 do
    up_p = proj[up_i]
    up_p[9] = up_p[9] + 23
    if up_p[7] == 0 then
      up_p[5] = up_p[5] - 0.012
      up_x, up_y, up_z, up_g, up_w, up_c = map_collide(up_p[1], up_p[2], up_p[3], up_p[4], up_p[5], up_p[6], 0.1, 0.25)
      if up_w then
        up_p[4] = -up_p[4] * 0.3
        up_p[6] = -up_p[6] * 0.3
      end
      up_p[1] = up_x
      up_p[2] = up_y
      up_p[3] = up_z
      up_p[8] = up_p[8] + 1
      if up_g or up_p[8] > 150 then land_projectile(up_p) end
    elseif up_p[0] == TH_PIPE then
      up_p[8] = up_p[8] - 1
      lure_x = up_p[1]
      lure_y = up_p[2]
      lure_z = up_p[3]
      -- beeps speed up as the fuse burns down
      up_rate = 8 + flr(up_p[8] / 10)
      if up_p[8] % up_rate == 0 then sfx("beep.wav") end
      if up_p[8] <= 0 then
        pipe_explode(up_p[1], up_p[2], up_p[3])
        lure_t = 0
        del(proj, up_i)
      end
    else
      del(proj, up_i)
    end
    up_i = up_i - 1
  end
  -- bile lure follows a drenched zombie around
  if lure_t > 0 then
    lure_t = lure_t - 1
    if lure_id >= 0 then
      ul_i = find_by_id(lure_id)
      if ul_i >= 0 and zombies[ul_i][ST] ~= S_DYING then
        lure_x = zombies[ul_i][ZX]
        lure_y = zombies[ul_i][ZY]
        lure_z = zombies[ul_i][ZZ]
      else
        lure_id = -1
      end
    end
  end
  ub_i = len(bile_splats) - 1
  while ub_i >= 0 do
    bile_splats[ub_i][2] = bile_splats[ub_i][2] - 1
    if bile_splats[ub_i][2] <= 0 then del(bile_splats, ub_i) end
    ub_i = ub_i - 1
  end
  update_burning()
end

function land_projectile(lp)
  lp[7] = 1
  lp[4] = 0
  lp[5] = 0
  lp[6] = 0
  if lp[0] == TH_PIPE then
    lp[8] = PIPE_FUSE
    lure_kind = TH_PIPE
    lure_t = PIPE_FUSE
    lure_id = -1
    lure_x = lp[1]
    lure_y = lp[2]
    lure_z = lp[3]
    alert_infected(lp[1], lp[3], 30)
  else
    sfx("jar.wav")
    add(bile_splats, L{lp[1], lp[3], BILE_TIME, lp[2]})
    lure_kind = TH_BILE
    lure_t = BILE_TIME
    lure_x = lp[1]
    lure_y = lp[2]
    lure_z = lp[3]
    lure_id = -1
    -- splashed one of them? the horde goes for that one
    lb_best = 1.8
    lb_i = 0
    while lb_i < len(zombies) do
      lb_z = zombies[lb_i]
      if lb_z[ST] ~= S_DYING and abs(lb_z[ZY] - lp[2]) < 2 then
        lb_d = dist2d(lb_z[ZX], lb_z[ZZ], lp[1], lp[3])
        if lb_d < lb_best then
          lb_best = lb_d
          lure_id = lb_z[ID]
        end
      end
      lb_i = lb_i + 1
    end
    if lure_id >= 0 then say("Biled one - they'll tear it apart!") else say("Bile down - here they come!") end
    alert_infected(lp[1], lp[3], 35)
  end
end

function pipe_explode(x, y, z)
  sfx("boom.wav")
  shake = 16
  add(rings, L{x, z, 24, y - 0.2})
  add(rings, L{x, z, 16, y - 0.2})
  pe_i = 0
  while pe_i < len(zombies) do
    pe_z = zombies[pe_i]
    if pe_z[ST] ~= S_DYING and abs(pe_z[ZY] - y) < 2.5 then
      pe_d = dist2d(pe_z[ZX], pe_z[ZZ], x, z)
      if pe_d < 5.5 then
        pe_a = atan2(pe_z[ZX] - x, pe_z[ZZ] - z)
        pe_dmg = 1000
        if pe_z[ZT] == T_JUGGERNAUT then pe_dmg = 500 end
        damage_zombie(pe_z, pe_dmg, pe_a, 0.5)
      end
    end
    pe_i = pe_i + 1
  end
  if dist2d(px, pz, x, z) < 3.5 and abs(py - y) < 2 then
    damage_player(30)
    knock_x = (px - x) * 0.15
    knock_z = (pz - z) * 0.15
  end
end

-- is this common infected chasing a lure instead of the player? (sets lu_x, lu_z)
function lured(lz)
  if lure_t <= 0 or lz[ZT] ~= T_SHAMBLER then return false end
  if lz[ID] == lure_id then return false end
  if abs(lz[ZY] - lure_y) > 2.5 then return false end
  if dist2d(lz[ZX], lz[ZZ], lure_x, lure_z) > 32 then return false end
  lu_x = lure_x
  lu_z = lure_z
  return true
end

-- incendiary rounds / burning infected
function ignite(iz)
  if iz[BURN] <= 0 then sfx("ignite.wav") end
  iz[BURN] = 300
  if iz[ST] == S_IDLE then iz[ST] = S_CHASE end
end

function update_burning()
  if frame % 15 ~= 0 then return end
  ub_i = 0
  while ub_i < len(zombies) do
    ub_z = zombies[ub_i]
    if ub_z[BURN] > 0 and ub_z[ST] ~= S_DYING then
      ub_dmg = 7
      if ub_z[ZT] == T_JUGGERNAUT then ub_dmg = 30 end
      damage_zombie(ub_z, ub_dmg, 0, 0)
    end
    ub_i = ub_i + 1
  end
end

-- ------------------------------------------------------------------- drawing
function draw_throwables()
  dt_top = floor_of(cam_ty) * FLOOR_H + 1.5
  dt_bob = sin(frame * 4) * 0.05
  dt_i = 0
  while dt_i < len(pipe_pickups) do
    dt_p = pipe_pickups[dt_i]
    if dt_p[2] == 1 and dt_p[3] <= dt_top and dist2d(px, pz, dt_p[0], dt_p[1]) < 22 then
      model_draw("props_pipebomb.glb", dt_p[0], dt_p[3] + 0.05 + dt_bob, dt_p[1], 0, frame * 2, 0, 1.6)
      if frame % 40 < 20 then billboard("glow_red.png", dt_p[0], dt_p[3] + 0.5, dt_p[1], 0.4, 0.4) end
    end
    dt_i = dt_i + 1
  end
  dt_i = 0
  while dt_i < len(bile_pickups) do
    dt_p = bile_pickups[dt_i]
    if dt_p[2] == 1 and dt_p[3] <= dt_top and dist2d(px, pz, dt_p[0], dt_p[1]) < 22 then
      model_draw("props_bile.glb", dt_p[0], dt_p[3] + 0.05 + dt_bob, dt_p[1], 0, frame * 2, 0, 1.6)
    end
    dt_i = dt_i + 1
  end
  dt_i = 0
  while dt_i < len(fire_pickups) do
    dt_p = fire_pickups[dt_i]
    if dt_p[2] == 1 and dt_p[3] <= dt_top and dist2d(px, pz, dt_p[0], dt_p[1]) < 22 then
      model_draw("props_fireammo.glb", dt_p[0], dt_p[3] + 0.02, dt_p[1], 0, 30, 0, 1.3)
      billboard("fire.png", dt_p[0], dt_p[3] + 0.9 + dt_bob, dt_p[1], 0.45, 0.45)
    end
    dt_i = dt_i + 1
  end
  dt_i = 0
  while dt_i < len(racks) do
    dt_r = racks[dt_i]
    if dt_r[2] <= dt_top and frame % 60 < 40 then billboard("glow.png", dt_r[0], dt_r[2] + 1.6, dt_r[1] - 0.5, 0.5, 0.5) end
    dt_i = dt_i + 1
  end
  dt_i = 0
  while dt_i < len(bile_splats) do
    dt_s = bile_splats[dt_i]
    if dt_s[3] <= dt_top + 0.5 then plane_tex("acid.png", dt_s[0], dt_s[3] + 0.08, dt_s[1], 2.4, 2.4, dt_i * 70) end
    dt_i = dt_i + 1
  end
  dt_i = 0
  while dt_i < len(proj) do
    dt_p = proj[dt_i]
    if dt_p[0] == TH_PIPE then
      model_draw("props_pipebomb.glb", dt_p[1], dt_p[2], dt_p[3], 0, dt_p[9], 0, 1.6)
      if dt_p[7] == 1 and frame % 12 < 6 then billboard("glow_red.png", dt_p[1], dt_p[2] + 0.4, dt_p[3], 0.9, 0.9) end
    else
      model_draw("props_bile.glb", dt_p[1], dt_p[2], dt_p[3], dt_p[9], 0, 0, 1.6)
    end
    dt_i = dt_i + 1
  end
  -- green haze over a biled zombie
  if lure_t > 0 and lure_kind == TH_BILE and frame % 10 < 7 then billboard("acid.png", lure_x, lure_y + 1.2, lure_z, 1.2, 1.6) end
end
