-- LEFT2EXTRACT - in-game HUD on both screens (portrait, EKG, radar, objectives)

function hp_color()
  if hp > 60 then return 0x50C878 end
  if hp > 30 then return 0xE0B040 end
  return 0xE04040
end

-- ---------------------------------------------------------------- EKG monitor
function reset_ekg()
  ekg = L{}
  ek_i = 0
  while ek_i < 100 do
    add(ekg, 0)
    ek_i = ek_i + 1
  end
  ekg_pos = 0
  ekg_phase = 0
end

function ekg_bpm()
  if hp <= 0 then return 0 end
  eb_b = 142
  if hp > 60 then eb_b = 72 elseif hp > 30 then eb_b = 108 end
  if adren_t > 0 then eb_b = eb_b + 40 end
  return eb_b
end

-- one heartbeat (P wave, QRS spike, T wave) as a function of phase 0..1
function ekg_wave(p)
  if p < 0.1 then return 0.15 * sin(p / 0.1 * 180) end
  if p > 0.16 and p < 0.18 then return -0.2 end
  if p >= 0.18 and p < 0.22 then return 1.0 - abs(p - 0.2) / 0.02 end
  if p >= 0.22 and p < 0.25 then return -0.35 end
  if p > 0.4 and p < 0.55 then return 0.3 * sin((p - 0.4) / 0.15 * 180) end
  return 0
end

function update_ekg()
  ue_bpm = ekg_bpm()
  ue_s = 0
  if ue_bpm > 0 then
    ekg_phase = ekg_phase + ue_bpm / 3600
    if hp <= 30 then ekg_phase = ekg_phase + rnd(0.004) end    -- irregular when critical
    if ekg_phase >= 1 then ekg_phase = ekg_phase - 1 end
    ue_s = ekg_wave(ekg_phase) + rnd(0.04) - 0.02
  end
  ekg[ekg_pos] = ue_s
  ekg_pos = (ekg_pos + 1) % 100
end

function draw_ekg(x, y)
  rectfill(x, y, 100, 56, 0x041810)
  de_g = 0
  while de_g < 100 do
    line(x + de_g, y, x + de_g, y + 55, 0x0A2A1A)
    de_g = de_g + 10
  end
  line(x, y + 28, x + 99, y + 28, 0x0A2A1A)
  de_col = hp_color()
  if hp <= 0 then de_col = 0x8A949E end
  de_i = 0
  while de_i < 99 do
    de_gap = (de_i - ekg_pos + 100) % 100
    if de_gap > 3 then
      line(x + de_i, y + 34 - ekg[de_i] * 22, x + de_i + 1, y + 34 - ekg[de_i + 1] * 22, de_col)
    end
    de_i = de_i + 1
  end
  rect(x, y, 100, 56, 0x2A4A38)
  if hp <= 0 then
    print("NO PULSE", x + 26, y + 4, 0xE04040)
  else
    print("HR " .. ekg_bpm(), x + 4, y + 4, de_col)
  end
end

function draw_portrait(x, y)
  if hp > 60 then spr("portrait_ok.png", x, y)
  elseif hp > 30 then spr("portrait_hurt.png", x, y)
  else spr("portrait_crit.png", x, y) end
  if hurt_t > 0 then rectfill(x, y, 56, 56, rgba(255, 30, 20, hurt_t * 12)) end
  if hp <= 0 then
    if frame % 4 < 2 then spr_ext("noise0.png", x, y, 0.4375, 0.4375) else spr_ext("noise1.png", x, y, 0.4375, 0.4375, 0, true, false) end
    rectfill(x, y + 22, 56, 12, rgba(0, 0, 0, 200))
    print("NO SIGNAL", x + 2, y + 24, 0xFF4030)
  end
  rectfill(x, y + 47, 56, 9, rgba(0, 0, 0, 170))
  print("CARRIER", x + 2, y + 48, 0x9AE0FF)
end

-- bodycam timecode HH:MM:SS from frames
function fmt_tc(frames)
  ftc_s = flr(frames / 60)
  ftc_h = flr(ftc_s / 3600)
  ftc_m = flr(ftc_s / 60) % 60
  ftc_s = ftc_s % 60
  ftc_t = ""
  if ftc_h < 10 then ftc_t = "0" end
  ftc_t = ftc_t .. ftc_h .. ":"
  if ftc_m < 10 then ftc_t = ftc_t .. "0" end
  ftc_t = ftc_t .. ftc_m .. ":"
  if ftc_s < 10 then ftc_t = ftc_t .. "0" end
  return ftc_t .. ftc_s
end

-- the Carrier's bodycam feed: LIVE tag while alive
function draw_live_tag()
  rectfill(116, 4, 118, 13, rgba(0, 0, 0, 140))
  if frame % 60 < 40 then circfill(124, 10, 3, 0xFF2A20) else circ(124, 10, 3, 0x802018) end
  print("LIVE", 131, 6, 0xFF4A3A)
  print(fmt_tc(mission_t), 160, 6, 0xC8D0D8)
  print("CAM-01", 116, 230, rgba(200, 210, 220, 140))
end

-- death: the feed glitches, then cuts to static and SIGNAL LOST
function draw_signal_lost()
  sl_k = min(1, dead_t / 50)
  if dead_t < 50 then
    -- glitching: torn bands and a few static strips
    sl_n = 3 + flr(sl_k * 14)
    sl_i = 0
    while sl_i < sl_n do
      sl_y = rnd(240)
      sl_h = 2 + rnd(10)
      if rnd(1) < 0.5 then
        spr_ext("noise0.png", rnd(80) - 80, sl_y, 4, sl_h / 128)
      else
        rectfill(0, sl_y, 400, sl_h, rgba(rnd(80), rnd(255), rnd(255), 90))
      end
      sl_i = sl_i + 1
    end
    rectfill(0, 0, 400, 240, rgba(0, 0, 0, flr(sl_k * 120)))
    if frame % 8 < 4 then
      circfill(124, 10, 3, 0xFF2A20)
      print("LIVE", 131, 6, 0xFF4A3A)
    end
    return
  end
  -- full static
  sl_ox = rnd(60)
  sl_oy = rnd(60)
  if frame % 4 < 2 then
    spr_ext("noise0.png", -sl_ox, -sl_oy, 3.6, 2.6)
  else
    spr_ext("noise1.png", -sl_ox, -sl_oy, 3.6, 2.6, 0, true, true)
  end
  rectfill(0, 0, 400, 240, rgba(0, 0, 0, 110))
  sl_r = (frame * 3) % 260 - 10
  rectfill(0, sl_r, 400, 6, rgba(255, 255, 255, 40))
  rectfill(40, 64, 320, 118, rgba(0, 0, 0, 215))
  rect(40, 64, 320, 118, 0x5A1A14)
  print_center("SIGNAL LOST", 200, 74, 0xFF3A2A, 3)
  print_center("CAM-01  //  THE CARRIER  //  NO CARRIER", 200, 108, 0x8A949E)
  if game_mode == 1 then
    print_center("SURVIVED " .. fmt_time(surv_t), 200, 124, 0xFFD040, 1.5)
    sl_r = "NO MEDAL"
    if surv_medal == 1 then sl_r = "BRONZE MEDAL" end
    if surv_medal == 2 then sl_r = "SILVER MEDAL" end
    if surv_medal == 3 then sl_r = "GOLD MEDAL" end
    if new_best then sl_r = sl_r .. "   NEW BEST!" end
    print_center(sl_r .. "   " .. kills .. " KILLS", 200, 144, 0xE8E0CC)
  else
    print_center("LAST FEED " .. fmt_tc(mission_t) .. "   " .. kills .. " INFECTED PUT DOWN", 200, 130, 0xE8E0CC)
  end
  if dead_t > 70 then print_center("A: RECONNECT    START: TITLE", 200, 164, 0xC8D0D8) end
end

-- ---------------------------------------------------------------- top screen
function draw_top_hud()
  if game_state == 1 then
    -- outro: cinematic letterbox only
    rectfill(0, 0, 400, 22, 0x000000)
    rectfill(0, 218, 400, 22, 0x000000)
    if outro_t > 30 and outro_t < 290 then
      print_center("EXTRACTED", 200, 60, 0x80FF90, 3)
      print_center(kills .. " INFECTED PUT DOWN", 200, 100, 0xE8E0CC)
    end
    print("A: SKIP", 344, 226, 0x8A949E)
    return
  end
  if hurt_t > 0 or (hp < 30 and hp > 0) then
    th_a = hurt_t * 12
    if hp < 30 then th_a = max(th_a, 40 + sin(frame * 8) * 30) end
    rectfill(0, 0, 400, 10, rgba(160, 0, 0, th_a))
    rectfill(0, 230, 400, 10, rgba(160, 0, 0, th_a))
    rectfill(0, 0, 10, 240, rgba(160, 0, 0, th_a))
    rectfill(390, 0, 10, 240, rgba(160, 0, 0, th_a))
  end

  if game_state == 2 then
    draw_signal_lost()
    return
  end
  draw_live_tag()
  rectfill(6, 6, 104, 10, rgba(0, 0, 0, 150))
  rectfill(8, 8, hp, 6, hp_color())
  th_ammo = mag[weapon] .. " / " .. reserve[weapon]
  if weapon >= 3 then th_ammo = mag[weapon] .. " / --" end
  if weapon >= 5 then th_ammo = "MELEE" end
  print(W_NAME[weapon] .. "  " .. th_ammo, 262, 6, 0xE8E0CC)
  if fire_rounds > 0 and weapon < 3 then print("INCENDIARY " .. fire_rounds, 262, 30, 0xFF9030) end
  if lure_t > 0 then
    if lure_kind == TH_PIPE then print_center("PIPE BOMB " .. (flr(lure_t / 60) + 1), 200, 52, 0xFF6040) else print_center("BILE", 200, 52, 0x9AE040) end
  end
  if reload_t > 0 then print("RELOADING", 300, 18, 0xE0B040) end

  -- lock-on brackets over the target
  th_l = find_by_id(lock_id)
  if th_l >= 0 then
    th_lz = zombies[th_l]
    th_h = 1.1
    if th_lz[ZT] == T_JUGGERNAUT then th_h = 2.2 end
    th_sx, th_sy, th_vis = world_to_screen(th_lz[ZX], th_lz[ZY] + th_h, th_lz[ZZ])
    if th_vis then
      th_sc = 1.0 + sin(frame * 15) * 0.08
      spr_ext("lock.png", th_sx - 16 * th_sc, th_sy - 16 * th_sc, th_sc, th_sc)
    end
  end

  if game_mode == 0 and game_state == 0 then
    th_tx, th_tz = objective_target()
    th_sx, th_sy, th_vis = world_to_screen(th_tx, obj_y + 3.0 + sin(frame * 5) * 0.2, th_tz)
    if th_vis and th_sx > 0 and th_sx < 400 and th_sy > 0 and th_sy < 240 then
      spr("marker.png", th_sx - 16, th_sy - 16)
    end
  end

  if game_mode == 1 then
    print_center(fmt_time(surv_t), 200, 20, 0xFFD040, 2)
  elseif campaign == 1 then
    if radio_called and hum_state == 0 then
      print_center("CONVOY IN " .. flr(finale_t / 60), 200, 22, 0xFFD040, 1.5)
    elseif hum_state == 1 or hum_state == 2 then
      print_center("STAND CLEAR!", 200, 22, 0xFF6040, 1.5)
    elseif hum_state == 3 and game_state == 0 then
      print_center("GET IN THE HUMVEE!", 200, 22, 0xFFD040, 1.5)
    end
    if game_state == 0 and objective_floor_hint() ~= "" then print_center(objective_floor_hint(), 200, 226, 0x9AE0FF) end
  elseif radio_called and heli_state == 0 then
    print_center("EXTRACTION IN " .. flr(finale_t / 60), 200, 22, 0xFFD040, 1.5)
  elseif heli_state == 1 then
    print_center("HELICOPTER INBOUND", 200, 22, 0xFFD040, 1.5)
  elseif heli_state == 2 and game_state == 0 then
    print_center("GET TO THE LZ!", 200, 22, 0xFFD040, 1.5)
  end

  if prompt ~= "" and game_state == 0 then
    print_center(upper(prompt), 200, 196, 0xFFFFFF)
    if interact_t > 0 then
      rectfill(140, 210, 120, 6, rgba(0, 0, 0, 160))
      rectfill(140, 210, 120 * min(1, interact_t / interact_need), 6, 0xFFD040)
    end
  end

  if heal_t > 0 then
    th_need = HEAL_TIME
    print_center("HEALING", 200, 172, 0x80FF90)
    rectfill(140, 184, 120, 6, rgba(0, 0, 0, 160))
    rectfill(140, 184, 120 * heal_t / th_need, 6, 0x50C878)
  end
  if adren_t > 0 then
    print("ADRENALINE", 8, 20, 0x40C0FF)
    rectfill(8, 30, 100 * adren_t / ADREN_TIME, 3, 0x40C0FF)
    if frame % 30 < 4 then rect(0, 0, 400, 240, 0x40C0FF) end
  end
  if message_t > 0 then print_center(message, 200, 40, 0xC8E8FF) end
  if pinned and frame % 20 < 14 then print_center("PINNED!  PRESS B!", 200, 110, 0xFF5040, 2) end

  if game_state == 1 then
    if outro_t > 30 and outro_t < 290 then
      print_center("EXTRACTED", 200, 60, 0x80FF90, 3)
      print_center(kills .. " INFECTED PUT DOWN", 200, 100, 0xE8E0CC)
    end
    print("A: SKIP", 344, 226, 0x8A949E)
  elseif paused then
    rectfill(0, 92, 400, 56, rgba(0, 0, 0, 180))
    print_center("PAUSED", 200, 100, 0xFFFFFF, 2)
    print_center("START: RESUME    SELECT: QUIT TO TITLE", 200, 128, 0xC8D0D8)
  end
end

-- ---------------------------------------------------------------- bottom screen
function radar_point(wx, wz)
  rp_rx = wx - px
  rp_rz = wz - pz
  rp_u = rp_rx * ISO_RX + rp_rz * ISO_RZ
  rp_v = -(rp_rx * ISO_UX + rp_rz * ISO_UZ)
  return 248 + rp_u * 2.2, 108 + rp_v * 2.2, (rp_u * rp_u + rp_v * rp_v) < 26 * 26
end

function print_objective(y, done, text, col)
  rect(8, y, 8, 8, col)
  if done then rectfill(10, y + 2, 4, 4, col) end
  print(text, 20, y, col)
end

function draw_weapon_row(y, w)
  if w == weapon then rectfill(6, y - 2, 164, 12, 0x2E3A30) end
  dwr_c = 0x8A949E
  if w == weapon then dwr_c = 0xF0E8D0 end
  print(W_NAME[w], 10, y, dwr_c)
  if w >= 5 then print("MELEE", 118, y, dwr_c)
  elseif w >= 3 then print(mag[w] .. "/--", 118, y, dwr_c)
  else print(mag[w] .. "/" .. reserve[w], 118, y, dwr_c) end
  if w < 3 and fire_rounds > 0 then spr("icon_fire.png", 92, y - 4) end
end

function draw_game_bottom()
  cls(0x12161C)
  rectfill(0, 0, 320, 18, 0x1E242C)
  if game_mode == 1 and campaign == 1 then print("SURVIVAL - THE MAUL " .. (p_floor + 1) .. "F", 6, 5, 0xE0B040)
  elseif game_mode == 1 then print("SURVIVAL - THE PARK", 6, 5, 0xE0B040)
  elseif campaign == 1 then print(MALL_NAME .. "  " .. (p_floor + 1) .. "F", 6, 5, 0xE0B040)
  else print("SCHMITTS CREEK", 6, 5, 0xE0B040) end
  print("KILLS " .. kills, 252, 5, 0xC8D0D8)

  draw_portrait(8, 24)
  draw_ekg(70, 24)
  rectfill(8, 84, 162, 8, 0x30363E)
  rectfill(9, 85, 160 * hp / 100, 6, hp_color())

  draw_weapon_row(98, primary_w)
  draw_weapon_row(111, secondary_w)
  -- inventory slots: first aid / adrenaline / throwable (like L4D)
  rect(8, 124, 52, 26, 0x3A4048)
  rect(63, 124, 52, 26, 0x3A4048)
  rect(118, 124, 52, 26, 0x3A4048)
  if have_medkit then
    spr("icon_medkit.png", 10, 127)
    print("DOWN", 32, 132, 0xC8D0D8)
  else
    print("--", 28, 133, 0x4A525A)
  end
  if have_adren then
    spr("icon_adren.png", 66, 128)
    print("UP", 90, 132, 0xC8D0D8)
  elseif adren_t > 0 then
    print("ON", 82, 132, 0x40C0FF)
  else
    print("--", 83, 133, 0x4A525A)
  end
  if throwable == TH_PIPE then
    spr("icon_pipe.png", 120, 127)
    print("RIGHT", 141, 132, 0xC8D0D8)
  elseif throwable == TH_BILE then
    spr("icon_bile.png", 120, 127)
    print("RIGHT", 141, 132, 0xC8D0D8)
  else
    print("--", 138, 133, 0x4A525A)
  end

  if game_mode == 1 then
    print("TIME", 8, 156, 0x9AA4AE)
    print(fmt_time(surv_t), 50, 154, 0xFFD040, 1.5)
    db_next = "BRONZE 4:00"
    if surv_medal == 1 then db_next = "SILVER 7:00" end
    if surv_medal == 2 then db_next = "GOLD 10:00" end
    if surv_medal == 3 then db_next = "ALL MEDALS" end
    print("NEXT: " .. db_next, 8, 170, 0xC8D0D8)
    db_m = 0
    while db_m < surv_medal do
      spr("medal.png", 110 + db_m * 20, 152)
      db_m = db_m + 1
    end
    db_best = best_survival
    if campaign == 1 then db_best = best_survival_mall end
    print("BEST " .. fmt_time(db_best), 8, 184, 0x8A949E)
  elseif campaign == 1 then
    db_i = 0
    while db_i < 3 do
      db_c = 0xE8E0CC
      if relays[db_i][3] == 1 then db_c = 0x5A9A6A end
      print_objective(154 + db_i * 12, relays[db_i][3] == 1, "Relay: " .. relay_names[db_i], db_c)
      db_i = db_i + 1
    end
    db_c3 = 0x5A626A
    if relays_done >= 3 then db_c3 = 0xE8E0CC end
    if radio_called then db_c3 = 0x5A9A6A end
    print_objective(190, radio_called, "Radio the convoy (1F door)", db_c3)
  else
    db_c1 = 0xE8E0CC
    if power_on then db_c1 = 0x5A9A6A end
    print_objective(154, power_on, "Restore power (NW)", db_c1)
    db_c2 = 0xE8E0CC
    if have_case then db_c2 = 0x5A9A6A end
    print_objective(166, have_case, "Get supply case (NE)", db_c2)
    db_c3 = 0x5A626A
    if power_on and have_case then db_c3 = 0xE8E0CC end
    if radio_called then db_c3 = 0x5A9A6A end
    print_objective(178, radio_called, "Radio for evac (SE)", db_c3)
    if radio_called then
      db_c4 = 0xFFD040
      if game_state == 1 then db_c4 = 0x5A9A6A end
      print_objective(190, game_state == 1, "Survive + board heli", db_c4)
    end
  end

  draw_radar()

  print("R fire  L lock  B shove  X reload  Y swap", 6, 206, 0x6A747E)
  print("A use  DOWN kit  UP adren  RIGHT throw", 6, 220, 0x6A747E)
end

-- galleria: tell the player which way (up / down) the current objective is
function objective_floor_hint()
  if campaign ~= 1 or game_mode == 1 then return "" end
  oh_x, oh_z = objective_target()
  oh_f = floor_of(obj_y)
  if oh_f > p_floor then return "OBJECTIVE IS UPSTAIRS (" .. (oh_f + 1) .. "F)" end
  if oh_f < p_floor then return "OBJECTIVE IS DOWNSTAIRS (" .. (oh_f + 1) .. "F)" end
  return ""
end

-- ---------------------------------------------------------------- minimap
-- a pre-rendered floor plan (rotated to match the iso camera) scrolls under the player;
-- live blips are drawn on top and a circular mask trims it to the scope.
function radar_blip_icon(x, y, kind)
  if kind == 0 then
    rectfill(x - 2, y - 2, 5, 5, 0xF0F0F0)
    line(x - 1, y, x + 1, y, 0xE03020)
    line(x, y - 1, x, y + 1, 0xE03020)
  elseif kind == 1 then
    rectfill(x - 2, y - 1, 5, 3, 0xD0B040)
  elseif kind == 2 then
    rectfill(x - 1, y - 2, 3, 5, 0x40C0FF)
  else
    rectfill(x - 1, y - 1, 3, 3, kind)
  end
end

function radar_list(lst, kind, need_avail)
  rl_i = 0
  while rl_i < len(lst) do
    rl_p = lst[rl_i]
    rl_ok = true
    if need_avail == 1 and rl_p[2] ~= 1 then rl_ok = false end
    if need_avail == 2 and rl_p[2] > 0 then rl_ok = false end
    if rl_ok and abs(rl_p[3] - py) < 2.5 then
      rl_x, rl_y, rl_v = radar_point(rl_p[0], rl_p[1])
      if rl_v then radar_blip_icon(rl_x, rl_y, kind) end
    end
    rl_i = rl_i + 1
  end
end

function draw_radar()
  circfill(248, 108, 60, 0x0A1410)
  clip(188, 48, 121, 121)
  rd_pu = px * ISO_RX + pz * ISO_RZ
  rd_pv = -(px * ISO_UX + pz * ISO_UZ)
  if campaign == 1 then
    rd_img = "radar_mall0.png"
    if p_floor == 1 then rd_img = "radar_mall1.png" end
    if p_floor == 2 then rd_img = "radar_mall2.png" end
    spr(rd_img, 248 + (-35.355 - rd_pu) * 2.2, 108 + (-35.355 - rd_pv) * 2.2)
    -- escalators on this storey: a chevron pointing up or down the ramp
    rd_i = 0
    while rd_i < len(esc) do
      rd_e = esc[rd_i]
      rd_lo = rd_e[3]
      if p_floor == rd_lo or p_floor == rd_lo + 1 then
        rd_ax, rd_ay, rd_av = radar_point(rd_e[0], rd_e[1])
        rd_bx, rd_by, rd_bv = radar_point(rd_e[0], rd_e[2])
        rd_c = 0x60E0A0
        if p_floor ~= rd_lo then rd_c = 0xE0A060 end
        line(rd_ax, rd_ay, rd_bx, rd_by, rd_c)
        if p_floor == rd_lo then circfill(rd_bx, rd_by, 2, rd_c) else circfill(rd_ax, rd_ay, 2, rd_c) end
      end
      rd_i = rd_i + 1
    end
  else
    spr("radar_town.png", 248 + (-58.03 - rd_pu) * 2.2, 108 + (-58.03 - rd_pv) * 2.2)
  end
  -- range rings
  circ(248, 108, 20, rgba(120, 220, 160, 40))
  circ(248, 108, 40, rgba(120, 220, 160, 40))
  -- alarms (cars / shop windows)
  db_i = 0
  while db_i < len(cars) do
    if abs(cars[db_i][2] - py) < 2.5 then
      db_x, db_y, db_v = radar_point(cars[db_i][0], cars[db_i][1])
      if db_v and car_alarm[db_i] > 0 and frame % 24 < 12 then
        circ(db_x, db_y, 4, 0xFF4030)
        circ(db_x, db_y, 2 + (frame % 24) / 3, 0xFF4030)
      end
    end
    db_i = db_i + 1
  end
  -- supplies
  radar_list(medkits, 0, 1)
  radar_list(ammo_crates, 1, 2)
  radar_list(adren_pickups, 2, 1)
  -- infected
  db_i = 0
  while db_i < len(zombies) do
    db_z = zombies[db_i]
    if db_z[ST] ~= S_DYING then
      db_x, db_y, db_v = radar_point(db_z[ZX], db_z[ZZ])
      if db_v and abs(db_z[ZY] - py) > 2.5 then
        circfill(db_x, db_y, 1, 0x603030)
      elseif db_v then
        if db_z[ID] == lock_id then circ(db_x, db_y, 4, 0xFF3A2A) end
        if db_z[ZT] == T_SHAMBLER then circfill(db_x, db_y, 1, 0xFF5040)
        elseif db_z[ZT] == T_JUGGERNAUT then
          circfill(db_x, db_y, 4, 0xFF8030)
          circ(db_x, db_y, 5 + (frame % 30) / 10, 0xFF8030)
        elseif db_z[ZT] == T_LEAPER then circfill(db_x, db_y, 2, 0xE070E0)
        elseif db_z[ZT] == T_BLOATER then circfill(db_x, db_y, 2, 0x90E040)
        else circfill(db_x, db_y, 2, 0xFFE040) end
      end
    end
    db_i = db_i + 1
  end
  -- live pipe bomb / bile lure
  if lure_t > 0 then
    db_x, db_y, db_v = radar_point(lure_x, lure_z)
    if db_v and frame % 16 < 10 then circ(db_x, db_y, 3, 0xFFFFFF) end
  end
  -- facing cone
  db_ax, db_ay, db_av = radar_point(px + sin(yaw - 30) * 9, pz + cos(yaw - 30) * 9)
  db_bx, db_by, db_bv = radar_point(px + sin(yaw + 30) * 9, pz + cos(yaw + 30) * 9)
  line(248, 108, db_ax, db_ay, rgba(127, 224, 255, 120))
  line(248, 108, db_bx, db_by, rgba(127, 224, 255, 120))
  if bots_on then bot_draw_radar() end
  spr("radar_mask.png", 184, 44)
  clip_reset()
  circ(248, 108, 60, 0x3A5A48)
  circ(248, 108, 61, 0x1E2E26)
  -- objective (pinned to the rim when off-scope)
  if game_mode == 0 then
    db_tx, db_tz = objective_target()
    db_x, db_y, db_v = radar_point(db_tx, db_tz)
    if not db_v then
      db_dx = db_x - 248
      db_dy = db_y - 108
      db_l = sqrt(db_dx * db_dx + db_dy * db_dy) + 0.01
      db_x = 248 + db_dx / db_l * 56
      db_y = 108 + db_dy / db_l * 56
    end
    circfill(db_x, db_y, 4, 0xFFD040)
    circ(db_x, db_y, 5, 0x000000)
    if floor_of(obj_y) > p_floor then print("^", db_x - 2, db_y - 14, 0xFFD040) end
    if floor_of(obj_y) < p_floor then print("v", db_x - 2, db_y + 6, 0xFFD040) end
  end
  circfill(248, 108, 3, 0x7FE0FF)
  circ(248, 108, 4, 0x000000)
  print("N", 286, 66, 0x9AB8A8)
end
