-- LEFT2EXTRACT - top screen: isometric camera, models, effects, storm

function update_camera()
  if game_state == 1 and campaign == 1 then
    -- outro: chase-cam on the humvee as it tears out across the car park
    cam_tx = cam_tx + (hum_x - cam_tx) * 0.12
    cam_tz = cam_tz + (hum_z - cam_tz) * 0.12
    cam_ty = cam_ty + (0 - cam_ty) * 0.1
    cam_ex = cam_tx + CAM_OX * 1.5
    cam_ey = CAM_OY * 1.3
    cam_ez = cam_tz + CAM_OZ * 1.5
    cam_lx = cam_tx
    cam_ly = 0.8
    cam_lz = cam_tz
  elseif game_state == 1 then
    -- outro: follow the helicopter out of town, rising with it
    cam_tx = cam_tx + (heli_x - cam_tx) * 0.06
    cam_tz = cam_tz + (heli_z - cam_tz) * 0.06
    cam_ex = cam_tx + CAM_OX * 2.4
    cam_ey = CAM_OY * 1.6 + heli_y
    cam_ez = cam_tz + CAM_OZ * 2.4
    cam_lx = cam_tx
    cam_ly = heli_y * 0.8
    cam_lz = cam_tz
  else
    uc_fx = px
    uc_fz = pz
    uc_fy = py
    if campaign == 1 and (hum_state == 1 or hum_state == 2) then
      -- frame the crash: look between the Carrier and the incoming humvee
      uc_fx = (px + hum_x) * 0.5
      uc_fz = (pz + clamp(hum_z, -40, 30)) * 0.5
    end
    cam_tx = cam_tx + (uc_fx - cam_tx) * 0.2
    cam_tz = cam_tz + (uc_fz - cam_tz) * 0.2
    cam_ty = cam_ty + (uc_fy - 0.1 - cam_ty) * 0.15
    cam_ex = cam_tx + CAM_OX
    cam_ey = cam_ty + CAM_OY
    cam_ez = cam_tz + CAM_OZ
    cam_lx = cam_tx
    cam_ly = cam_ty + 0.8
    cam_lz = cam_tz
  end
  cam_sx = 0
  cam_sy = 0
  if shake > 0 then
    cam_sx = (rnd(2) - 1) * shake * 0.03
    cam_sy = (rnd(2) - 1) * shake * 0.03
  end
end

SWOOSH_ROT0 = 0

function draw_trooper()
  dt_ry = yaw
  plane_tex("shadow.png", px, py + 0.05, pz, 1.0, 1.0)
  carrier_pose()
  dt_y = py
  dt_arms = W_ARMS[weapon]
  if heal_t > 0 then
    dt_y = py - 0.1
    model_draw("carrier_idle.glb", px, dt_y, pz, 0, dt_ry, 0, 1.0)
  elseif shove_anim > 0 then
    dt_arms = W_ARMS_SHOVE[weapon]
    model_draw("carrier_shove.glb", px, py, pz, 0, dt_ry, 0, 1.0)
  elseif moving then
    dt_f = flr(run_t * 4) % 4
    if dt_f == 0 then model_draw("carrier_run0.glb", px, py, pz, 0, dt_ry, 0, 1.0)
    elseif dt_f == 1 then model_draw("carrier_run1.glb", px, py, pz, 0, dt_ry, 0, 1.0)
    elseif dt_f == 2 then model_draw("carrier_run2.glb", px, py, pz, 0, dt_ry, 0, 1.0)
    else model_draw("carrier_run3.glb", px, py, pz, 0, dt_ry, 0, 1.0)
    end
  else
    model_draw("carrier_idle.glb", px, py, pz, 0, dt_ry, 0, 1.0)
  end
  -- arms + gun ride on the torso pivot, pitched by the pose's lean
  dt_ary = dt_ry
  if swing_t > 0 then
    -- melee swing: the arms and weapon sweep across the arc from one side to the other
    dt_k = (12 - swing_t) / 12
    dt_ary = dt_ry + swing_dir * (W_ARC[weapon] * 0.55) * (1 - 2 * dt_k)
  end
  model_draw(dt_arms, px, dt_y + 0.95 + cpo_bob, pz, cpo_lean, dt_ary, 0, 1.0)
  if swing_t > 3 and weapon >= 5 then
    -- the swoosh: a pale arc on the ground plane showing exactly what the swing covers
    dt_r = W_RANGE[weapon] + 0.4
    dt_sw = dt_r * (2.0 + (12 - swing_t) * 0.03)
    plane_tex("swoosh.png", px, py + 1.0, pz, dt_sw, dt_sw, SWOOSH_ROT0 - dt_ry)
  end
  if muzzle_t > 0 then
    calc_muzzle()
    dt_ms = 0.8
    if weapon >= 3 then dt_ms = 0.55 end
    if weapon == 1 then dt_ms = 1.0 end
    billboard("muzzle.png", mz_x + sin(aim_yaw) * 0.12, mz_y, mz_z + cos(aim_yaw) * 0.12, dt_ms, dt_ms, frame * 37)
  end
end

function draw_one_infected(di_z)
  di_x = di_z[ZX]
  di_zz = di_z[ZZ]
  di_base = di_z[ZY]
  di_y = di_base
  di_rx = 0
  di_ry = di_z[YW]
  if di_z[ST] == S_CLIMB then
    climb_pose(di_z)
    di_y = di_base + cp_y
    di_rx = 30
    if di_z[CH] > 1.3 and cp_k < 0.55 then
      di_rx = -20                                   -- hugging the wall on the way up
      di_z[AN] = di_z[AN] + 3                       -- scrambling limbs
    end
  end
  if di_z[ST] == S_DYING then
    di_k = (45 - di_z[TM]) / 45
    di_rx = min(1, di_k * 2.5) * 80
    di_y = di_base - max(0, di_k - 0.5) * 1.2
  end
  di_t = di_z[ZT]
  di_step = flr(di_z[AN] / 16) % 2
  if di_t == T_SHAMBLER then
    if di_step == 0 then model_draw("shambler_a.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0)
    else model_draw("shambler_b.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0) end
  elseif di_t == T_LEAPER then
    if di_z[ST] == S_CROUCH or di_z[ST] == S_LEAP or di_z[ST] == S_PIN then
      model_draw("leaper_pounce.glb", di_x, di_y + 0.1, di_zz, di_rx, di_ry, 0, 1.0)
    else
      model_draw("leaper.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0)
    end
  elseif di_t == T_BLOATER then
    model_draw("bloater.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0 + sin(frame * 9 + di_z[AN]) * 0.04)
  elseif di_t == T_SCREAMER then
    di_s = 1.0
    if di_z[ST] == S_SCREAM then di_s = 1.0 + sin(frame * 40) * 0.05 end
    model_draw("screamer.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, di_s)
  else
    plane_tex("shadow.png", di_x, di_base + 0.05, di_zz, 2.6, 2.6)
    if campaign == 1 then
      -- the galleria's Santa never made it home
      if di_step == 0 then model_draw("juggernaut_santa_a.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0)
      else model_draw("juggernaut_santa_b.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0) end
    elseif di_step == 0 then model_draw("juggernaut_a.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0)
    else model_draw("juggernaut_b.glb", di_x, di_y, di_zz, di_rx, di_ry, 0, 1.0) end
  end
  if di_z[FL] > 0 then billboard("blood.png", di_x, di_y + 1.1, di_zz, 0.7, 0.7, frame * 20) end
  if di_z[BURN] > 0 then
    di_fs = 1.0 + sin(frame * 31 + di_z[ID] * 40) * 0.15
    if di_t == T_JUGGERNAUT then di_fs = di_fs * 2 end
    billboard("fire.png", di_x, di_y + 0.9 * di_fs, di_zz, 0.9 * di_fs, 1.4 * di_fs)
  end
  if di_z[ST] == S_SCREAM and frame % 20 < 10 then billboard("glow_red.png", di_x, di_y + 2.1, di_zz, 1.2, 1.2) end
end

function draw_world()
  if campaign == 1 then fog(0xB8C4CC, 26, 48) else fog(0x0A0E18, 14, 30) end
  camera(cam_ex + cam_sx, cam_ey + cam_sy, cam_ez, cam_lx, cam_ly, cam_lz, 9, 50)
  -- storeys above the camera's storey are cut away so the iso view can see in
  dw_top = floor_of(cam_ty) * FLOOR_H + 1.5
  if campaign == 1 then draw_mall_world() else map_draw() end

  -- ground decals
  dw_i = 0
  while dw_i < len(blood) do
    if blood[dw_i][3] <= dw_top then plane_tex("blood.png", blood[dw_i][0], blood[dw_i][3] + 0.07, blood[dw_i][1], blood[dw_i][2], blood[dw_i][2]) end
    dw_i = dw_i + 1
  end
  dw_i = 0
  while dw_i < len(acid) do
    dw_a = acid[dw_i]
    dw_s = 4.6 * min(1, (360 - dw_a[2]) / 20 + 0.3)
    plane_tex("acid.png", dw_a[0], dw_a[3] + 0.09, dw_a[1], dw_s, dw_s, frame)
    billboard("acid.png", dw_a[0], dw_a[3] + 0.8, dw_a[1], dw_s * 0.8, 1.6)
    dw_i = dw_i + 1
  end
  dw_i = 0
  while dw_i < len(rings) do
    dw_r = 1 + (24 - rings[dw_i][2]) * 0.25
    plane_tex("glow.png", rings[dw_i][0], rings[dw_i][3] + 0.1, rings[dw_i][1], dw_r * 2, dw_r * 2)
    dw_i = dw_i + 1
  end

  -- pickups
  dw_bob = sin(frame * 4) * 0.06
  dw_i = 0
  while dw_i < len(ammo_crates) do
    dw_c = ammo_crates[dw_i]
    if dw_c[2] <= 0 and dw_c[3] <= dw_top and dist2d(px, pz, dw_c[0], dw_c[1]) < 22 then model_draw("props_ammo.glb", dw_c[0], dw_c[3] + 0.05, dw_c[1], 0, frame, 0, 1.0) end
    dw_i = dw_i + 1
  end
  dw_i = 0
  while dw_i < len(medkits) do
    dw_m = medkits[dw_i]
    if dw_m[2] == 1 and dw_m[3] <= dw_top and dist2d(px, pz, dw_m[0], dw_m[1]) < 22 then model_draw("props_medkit.glb", dw_m[0], dw_m[3] + 0.1 + dw_bob + campaign * 0.72, dw_m[1], 0, frame * 2, 0, 1.0) end
    dw_i = dw_i + 1
  end

  dw_i = 0
  while dw_i < len(adren_pickups) do
    dw_p = adren_pickups[dw_i]
    if dw_p[2] == 1 and dw_p[3] <= dw_top and dist2d(px, pz, dw_p[0], dw_p[1]) < 22 then model_draw("props_adren.glb", dw_p[0], dw_p[3] + 0.05 + dw_bob, dw_p[1], 0, frame * 3, 0, 1.0) end
    dw_i = dw_i + 1
  end

  -- objectives
  if campaign == 1 then
    draw_mall_objects()
  else
    draw_town_objects()
  end

  if show_player then draw_trooper() end
  if bots_on then draw_bots() end
  -- lock-on ring under the locked target
  dw_l = find_by_id(lock_id)
  if dw_l >= 0 then
    dw_lz = zombies[dw_l]
    dw_ls = 1.3 + sin(frame * 12) * 0.15
    if dw_lz[ZT] == T_JUGGERNAUT then dw_ls = dw_ls * 2 end
    plane_tex("glow_red.png", dw_lz[ZX], dw_lz[ZY] + 0.06, dw_lz[ZZ], dw_ls, dw_ls)
  end
  dw_i = 0
  while dw_i < len(zombies) do
    dw_z = zombies[dw_i]
    if abs(dw_z[ZX] - cam_tx) < 22 and abs(dw_z[ZZ] - cam_tz) < 22 and dw_z[ZY] <= dw_top then draw_one_infected(dw_z) end
    dw_i = dw_i + 1
  end
  draw_throwables()
  if campaign == 1 then draw_mall_glass() end
  fog_off()
end

function draw_town_objects()
  dw_bob = sin(frame * 4) * 0.06
  if not have_case then
    model_draw("props_case.glb", CASE_X, 0.8, CASE_Z, 0, 30, 0, 1.0)
    billboard("glow.png", CASE_X, 1.3, CASE_Z, 0.9 + dw_bob, 0.9 + dw_bob)
  end
  if power_on then
    billboard("glow.png", SWITCH_X, 1.6, SWITCH_Z - 0.75, 0.7, 0.7)
  elseif frame % 40 < 20 then
    billboard("glow_red.png", SWITCH_X, 1.6, SWITCH_Z - 0.75, 0.7, 0.7)
  end
  model_draw("props_radio.glb", 16.0, 0.94, 19.0, 0, 180, 0, 1.0)
  if power_on and have_case and not radio_called and frame % 30 < 15 then billboard("glow.png", 16.0, 1.6, 19.0, 0.6, 0.6) end
  if radio_called then
    dw_i = 0
    while dw_i < 4 do
      dw_fx = LZ_X + sin(dw_i * 90 + 45) * 4.4
      dw_fz = LZ_Z + cos(dw_i * 90 + 45) * 4.4
      model_draw("props_flare.glb", dw_fx, 0.05, dw_fz, 0, 0, 0, 1.0)
      billboard("glow_red.png", dw_fx, 0.5, dw_fz, 1.4 + sin(frame * 23 + dw_i * 70) * 0.3, 1.4)
      dw_i = dw_i + 1
    end
  end

  -- blinking hazard lights on cars whose alarms are going
  dw_i = 0
  while dw_i < len(cars) do
    if car_alarm[dw_i] > 0 and frame % 24 < 12 then
      billboard("glow_red.png", cars[dw_i][0], 1.2, cars[dw_i][1], 2.4, 2.4)
    end
    dw_i = dw_i + 1
  end

  if heli_state > 0 then
    model_draw("heli.glb", heli_x, heli_y, heli_z, heli_tilt, heli_yaw, 0, 1.0)
    model_draw("heli_rotor.glb", heli_x, heli_y + 2.85, heli_z, 0, frame * heli_spin, 0, 1.0)
    if frame % 30 < 15 then billboard("glow_red.png", heli_x - sin(heli_yaw) * 6.2, heli_y + 2.4, heli_z - cos(heli_yaw) * 6.2, 0.6, 0.6) end
    if game_state == 1 and heli_y > 1 then
      -- searchlight sweeping the ground under the departing chopper
      billboard("glow.png", heli_x + sin(heli_yaw) * 2, 0.3, heli_z + cos(heli_yaw) * 2, 3 + heli_y * 0.2, 1.2)
    end
  end
end

function draw_storm_overlay()
  if campaign == 1 then
    -- indoors: the power browns out now and then
    if flash_t > 0 then rectfill(0, 0, 400, 240, rgba(0, 0, 0, 40 + flash_t * 12)) end
    return
  end
  -- rain streaks
  do_i = 0
  while do_i < len(rain) do
    do_r = rain[do_i]
    line(do_r[0], do_r[1], do_r[0] - do_r[2] * 0.3, do_r[1] + do_r[2] * 1.3, rgba(150, 170, 200, 120))
    do_i = do_i + 1
  end
  if flash_t > 0 then rectfill(0, 0, 400, 240, rgba(220, 230, 255, flash_t * 14)) end
end

function draw_game_top()
  if campaign == 1 then
    cls(0x9FC4E0)
  else
    cls(0x0A0E18)
    if flash_t > 6 then cls(0x6A7488) end
  end
  draw_world()

  -- tracer (2D, projected)
  if tracer_t > 0 then
    tr_ax, tr_ay, tr_av = world_to_screen(tracer[0], tracer_y, tracer[1])
    tr_bx, tr_by, tr_bv = world_to_screen(tracer[2], tracer_y, tracer[3])
    if tr_av and tr_bv then line(tr_ax, tr_ay, tr_bx, tr_by, rgba(255, 230, 150, 220)) end
  end

  if bots_on then draw_bots_overlay() end
  draw_storm_overlay()
  draw_top_hud()
  if game_state == 1 and outro_t > 300 then rectfill(0, 0, 400, 240, rgba(0, 0, 0, min(255, (outro_t - 300) * 4))) end
end
