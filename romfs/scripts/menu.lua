-- LEFT2EXTRACT - title screen and loadout menu

APP_TITLE = 0
APP_LOADOUT = 1
APP_PLAY = 2

function enter_title()
  app = APP_TITLE
  menu_sel = 0
  -- the title backdrop is always Schmitts Creek
  campaign = 0
  setup_campaign()
  if loaded_map ~= 0 then
    map_load("town6.glb")
    loaded_map = 0
  end
  cam_ty = 0
  p_floor = 0
  py = 0
  title_t = 0
  show_player = false
  zombies = L{}
  blood = L{}
  acid = L{}
  rings = L{}
  lock_id = -1
  next_zid = 0
  frame = 0
  -- a few wanderers shuffle through the backdrop
  px = 500
  pz = 500
  et_n = 0
  while et_n < 14 do
    et_x = rnd(40) - 20
    et_z = rnd(40) - 20
    spawn_y = 0
    if open_ground(et_x, 0, et_z) then spawn_infected(T_SHAMBLER, et_x, et_z, false) end
    et_n = et_n + 1
  end
  reset_storm()
  cam_ex = 0
  cam_ey = 7.5
  cam_ez = 16
  cam_lx = 0
  cam_ly = 1.5
  cam_lz = 0
  cam_sx = 0
  cam_sy = 0
  if music_track ~= 1 then
    music_loop("title_theme.wav")
    music_track = 1
  end
end

function update_title()
  title_t = title_t + 1
  frame = frame + 1
  update_storm()
  update_infected()
  -- slow orbit over the drowned crossroads
  ut_a = title_t * 0.06
  cam_ex = sin(ut_a) * 16
  cam_ey = 7.5
  cam_ez = cos(ut_a) * 16
  cam_lx = 0
  cam_ly = 1.5
  cam_lz = 0
  cam_sx = 0
  cam_sy = 0
  if btnp(KEY_UP) then
    menu_sel = (menu_sel + 3) % 4
    sfx("menu.wav")
  end
  if btnp(KEY_DOWN) then
    menu_sel = (menu_sel + 1) % 4
    sfx("menu.wav")
  end
  ut_tap = false
  ut_i = 0
  while ut_i < 4 do
    if touch_tap(20, 26 + ut_i * 40, 280, 36) then
      menu_sel = ut_i
      ut_tap = true
    end
    ut_i = ut_i + 1
  end
  if btnp(KEY_A) or ut_tap then
    sfx("objective.wav")
    -- 0: campaign Schmitts Creek, 1: campaign Galleria, 2: survival park, 3: survival Galleria
    game_mode = 0
    next_campaign = 0
    surv_map = 0
    if menu_sel == 1 then next_campaign = 1 end
    if menu_sel >= 2 then game_mode = 1 end
    if menu_sel == 3 then
      surv_map = 1
      next_campaign = 1
    end
    enter_loadout()
  end
end

function draw_title_top()
  cls(0x1A2230)
  if flash_t > 6 then cls(0x6A7488) end
  draw_world()
  rectfill(0, 0, 400, 240, rgba(0, 0, 0, 90))
  draw_storm_overlay()
  spr("logo.png", 22, 8)
  dt_y = 112
  dt_i = 0
  while dt_i < 4 do
    dt_txt = "CAMPAIGN 1 - SCHMITTS CREEK"
    if dt_i == 1 then dt_txt = "CAMPAIGN 2 - " .. MALL_NAME end
    if dt_i == 2 then dt_txt = "SURVIVAL - THE PARK" end
    if dt_i == 3 then dt_txt = "SURVIVAL - THE MAUL" end
    if dt_i == menu_sel then
      rectfill(22, dt_y + dt_i * 21 - 4, 4, 16, 0xE0402C)
      print(dt_txt, 34, dt_y + dt_i * 21, 0xF2EADA, 1.5)
    else
      print(dt_txt, 34, dt_y + dt_i * 21, 0x8A8678, 1.5)
    end
    dt_i = dt_i + 1
  end
  if title_t % 60 < 40 then print("PRESS A", 34, 206, 0xC8C0A8) end
end

function draw_title_bottom()
  cls(0x0E1114)
  rectfill(0, 0, 320, 18, 0x1E242C)
  print("SELECT A MODE", 8, 5, 0xE0B040)
  db_i = 0
  while db_i < 4 do
    db_y = 26 + db_i * 40
    db_c = 0x2A2E34
    if menu_sel == db_i then db_c = 0x3A2A24 end
    rectfill(20, db_y, 280, 36, db_c)
    rect(20, db_y, 280, 36, 0x6A5A4A)
    if db_i == 0 then
      print("SCHMITTS CREEK", 32, db_y + 5, 0xF2EADA, 1.5)
      print("Restore power, find the case, call evac.", 32, db_y + 21, 0xA8A090)
    elseif db_i == 1 then
      print(MALL_NAME, 32, db_y + 5, 0xF2EADA, 1.5)
      print("Midday. 3 storeys. Wire the relays.", 32, db_y + 21, 0xA8A090)
    elseif db_i == 2 then
      print("SURVIVAL - THE PARK", 32, db_y + 5, 0xF2EADA, 1.5)
      db_b = "Hold the park as long as you can."
      if best_survival > 0 then db_b = "Best " .. fmt_time(best_survival) .. ". Medals at 4/7/10 min." end
      print(db_b, 32, db_y + 21, 0xA8A090)
    elseif db_i == 3 then
      print("SURVIVAL - THE MAUL", 32, db_y + 5, 0xF2EADA, 1.5)
      db_b = "Three storeys, no exit. Hold out."
      if best_survival_mall > 0 then db_b = "Best " .. fmt_time(best_survival_mall) .. ". Medals at 4/7/10 min." end
      print(db_b, 32, db_y + 21, 0xA8A090)
    end
    db_i = db_i + 1
  end
  print("Up/Down choose   A select (or tap)", 32, 196, 0x6A747E)
  print("An original game by JCSuperstud - native build", 32, 222, 0x4A525A)
end

-- ---------------------------------------------------------------- loadout
PRIMARY_DESC_0 = "Accurate, steady. All-rounder."
PRIMARY_DESC_1 = "8 shells. Clears a crowd up close."
PRIMARY_DESC_2 = "Huge mag, fast fire, low damage."

function enter_loadout()
  app = APP_LOADOUT
  lo_col = 0
  lo_spin = 0
end

function update_loadout()
  frame = frame + 1
  lo_spin = lo_spin + 1
  if btnp(KEY_LEFT) or btnp(KEY_RIGHT) then
    lo_col = 1 - lo_col
    sfx("menu.wav")
  end
  if btnp(KEY_UP) then
    if lo_col == 0 then primary_w = (primary_w + 2) % 3 else secondary_w = 3 + (secondary_w - 3 + 5) % 6 end
    sfx("menu.wav")
  end
  if btnp(KEY_DOWN) then
    if lo_col == 0 then primary_w = (primary_w + 1) % 3 else secondary_w = 3 + (secondary_w - 3 + 1) % 6 end
    sfx("menu.wav")
  end
  -- bots: L / R (or tap the BOTS box) cycles 0-3
  if btnp(KEY_L) or touch_tap(8, 182, 74, 26) then
    bot_count = (bot_count + 1) % 4
    save("bot_count", bot_count)
    sfx("menu.wav")
  end
  if btnp(KEY_R) then
    bot_count = (bot_count + 3) % 4
    save("bot_count", bot_count)
    sfx("menu.wav")
  end
  -- touch: tap a weapon to pick it
  lu_i = 0
  while lu_i < 3 do
    if touch_tap(8, 40 + lu_i * 17, 150, 15) then
      primary_w = lu_i
      lo_col = 0
    end
    lu_i = lu_i + 1
  end
  lu_i = 0
  while lu_i < 6 do
    if touch_tap(166, 40 + lu_i * 17, 146, 15) then
      secondary_w = 3 + lu_i
      lo_col = 1
    end
    lu_i = lu_i + 1
  end
  if btnp(KEY_B) then
    sfx("back.wav")
    enter_title()
    return
  end
  if btnp(KEY_A) or btnp(KEY_START) or touch_tap(96, 182, 134, 26) then
    sfx("objective.wav")
    start_mission()
  end
end

function draw_loadout_top()
  cls(0x0A0C10)
  -- the barracks: the Carrier stands on the rug facing you, weapons on the rack behind
  dl_w = primary_w
  if lo_col == 1 then dl_w = secondary_w end
  camera(3.0, 1.75, 3.0, -0.35, 1.05, -0.35, 4, 55)
  fog(0x0A0C10, 7, 16)
  model_draw("barracks.glb", 0, 0, 0, 0, 0, 0, 1.0)
  dl_i = 0
  while dl_i < 5 do
    dl_gx = -1.3 + dl_i * 0.62
    -- the picked guns are off the rack (in the Carrier's hands or holstered): empty pegs
    if dl_i ~= primary_w and dl_i ~= secondary_w then model_draw(W_GUN[dl_i], dl_gx, 1.42, -3.02, 0, 90, 0, 1.0) end
    dl_i = dl_i + 1
  end
  -- a slow breath instead of a turntable: the model never spins
  dl_b = sin(lo_spin * 3) * 0.006
  model_draw("carrier_idle.glb", 0, dl_b, 0, 0, 45, 0, 1.0)
  model_draw(W_ARMS[dl_w], 0, 0.95 + dl_b, 0, 2.29, 45, 0, 1.0)
  -- bot squadmates waiting behind
  dl_i = 0
  while dl_i < bot_count do
    dl_bx = -0.9 + dl_i * 1.9
    dl_bz = 0.9 - dl_i * 1.9
    if dl_i == 2 then
      dl_bx = -1.2
      dl_bz = -1.2
    end
    model_draw("carrier_idle.glb", dl_bx, dl_b, dl_bz, 0, 30 + dl_i * 12, 0, 1.0)
    model_draw(W_ARMS[(primary_w + 1 + dl_i) % 3], dl_bx, 0.95 + dl_b, dl_bz, 2.29, 30 + dl_i * 12, 0, 1.0)
    dl_i = dl_i + 1
  end
  -- lamp glow and a rain-streaked window
  billboard("glow.png", 0.2, 1.93, -0.4, 0.35, 0.35)
  fog_off()
  rectfill(0, 0, 400, 34, rgba(0, 0, 0, 170))
  print("BARRACKS", 12, 8, 0xE0B040, 2)
  print("THE CARRIER", 12, 24, 0x9AE0FF)
  dl_mode = "SCHMITTS CREEK"
  if next_campaign == 1 then dl_mode = MALL_NAME end
  if game_mode == 1 then
    dl_mode = "SURVIVAL - THE PARK"
    if surv_map == 1 then dl_mode = "SURVIVAL - THE MAUL" end
  end
  print(dl_mode, 200, 12, 0xC8C0A8)
  rectfill(0, 196, 400, 44, rgba(0, 0, 0, 170))
  print("PRIMARY   " .. W_NAME[primary_w], 12, 204, 0xF2EADA)
  print("SIDEARM   " .. W_NAME[secondary_w], 12, 220, 0xF2EADA)
  dl_bt = "BOTS: OFF"
  if bot_count > 0 then dl_bt = "BOTS: " .. bot_count end
  print(dl_bt, 232, 204, 0x7FE0FF)
  if lo_spin % 60 < 40 then print("A: DEPLOY", 310, 212, 0x80FF90) end
end

function stat_bar(x, y, frac, col)
  rectfill(x, y, 60, 4, 0x2A2E34)
  rectfill(x, y, 60 * clamp(frac, 0, 1), 4, col)
end

function draw_loadout_bottom()
  cls(0x12161C)
  rectfill(0, 0, 320, 18, 0x1E242C)
  print("CHOOSE YOUR KIT", 8, 5, 0xE0B040)
  print("PRIMARY", 8, 27, 0x9AA4AE)
  print("SIDEARM / MELEE", 166, 27, 0x9AA4AE)
  dlb_i = 0
  while dlb_i < 3 do
    dlb_y = 40 + dlb_i * 17
    dlb_bg = 0x22282E
    if dlb_i == primary_w then dlb_bg = 0x2E3A30 end
    rectfill(8, dlb_y, 150, 15, dlb_bg)
    if lo_col == 0 and dlb_i == primary_w then rect(8, dlb_y, 150, 15, 0xE0402C) end
    print(W_NAME[dlb_i], 14, dlb_y + 4, 0xF0E8D0)
    dlb_i = dlb_i + 1
  end
  dlb_i = 3
  while dlb_i < 9 do
    dlb_y = 40 + (dlb_i - 3) * 17
    dlb_bg = 0x22282E
    if dlb_i == secondary_w then dlb_bg = 0x2E3A30 end
    rectfill(166, dlb_y, 146, 15, dlb_bg)
    if lo_col == 1 and dlb_i == secondary_w then rect(166, dlb_y, 146, 15, 0xE0402C) end
    print(W_NAME[dlb_i], 172, dlb_y + 4, 0xF0E8D0)
    if dlb_i >= 5 then print("M", 300, dlb_y + 4, 0xE0B040) end
    dlb_i = dlb_i + 1
  end
  -- stats for the highlighted weapon
  dlb_w = primary_w
  if lo_col == 1 then dlb_w = secondary_w end
  rectfill(8, 94, 150, 82, 0x1A1E24)
  print(W_NAME[dlb_w], 14, 98, 0xFFD040)
  print("DAMAGE", 14, 112, 0x9AA4AE)
  stat_bar(70, 114, W_DMG[dlb_w] / 160 + 0.1, 0xE0402C)
  if dlb_w == 1 then stat_bar(70, 114, 0.85, 0xE0402C) end
  print("RATE", 14, 124, 0x9AA4AE)
  stat_bar(70, 126, 6 / W_CD[dlb_w], 0xE0B040)
  if dlb_w >= 5 then
    print("ARC", 14, 136, 0x9AA4AE)
    stat_bar(70, 138, W_ARC[dlb_w] / 150, 0x7FE0FF)
  else
    print("MAG", 14, 136, 0x9AA4AE)
    stat_bar(70, 138, W_MAG[dlb_w] / 40, 0x50C878)
  end
  dlb_desc = "Reliable backup. Infinite ammo."
  if dlb_w == 0 then dlb_desc = PRIMARY_DESC_0 end
  if dlb_w == 1 then dlb_desc = PRIMARY_DESC_1 end
  if dlb_w == 2 then dlb_desc = PRIMARY_DESC_2 end
  if dlb_w == 4 then dlb_desc = "6 heavy rounds. Slow. Infinite ammo." end
  if dlb_w == 5 then dlb_desc = "CLANG. Wide swing, knocks them flat." end
  if dlb_w == 6 then dlb_desc = "Fast jabs, tight arc. Staggers." end
  if dlb_w == 7 then dlb_desc = "Long reach, clean cuts. Wide arc." end
  if dlb_w == 8 then dlb_desc = "Slow, brutal, widest arc. Chops crowds." end
  print_wrap(dlb_desc, 14, 150, 140, 0xC8D0D8)
  rectfill(166, 145, 146, 31, 0x1A1E24)
  print("Melee: hold R to swing.", 172, 150, 0x8A949E)
  print("Hits all in the arc.", 172, 162, 0x8A949E)

  -- bots toggle
  rectfill(8, 182, 82, 26, 0x22303A)
  rect(8, 182, 82, 26, 0x7FE0FF)
  print("BOTS  " .. bot_count, 16, 186, 0xF0F8FF)
  print("L / R", 16, 197, 0x8A949E)
  rectfill(96, 182, 134, 26, 0x2E4A34)
  rect(96, 182, 134, 26, 0x80FF90)
  print_center("DEPLOY", 163, 190, 0xF0FFF0, 1.5)
  print("D-Pad kit  L/R bots  A go  B back", 22, 224, 0x6A747E)
end
