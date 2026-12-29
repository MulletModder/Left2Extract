-- LEFT2EXTRACT
-- An isometric survival shooter. Schmitts Creek has fallen.
--   CAMPAIGN: restore the power, recover the supply case, radio for extraction
--             and survive until the helicopter lands.
--   SURVIVAL: hold the park against endless, escalating hordes. Medals at 4/7/10 min.
--
-- Everything in this project is original: the Carrier, the infected, the town,
-- the logo, the music and the sound effects.

function init()
  map_load("town6.glb")
  loaded_map = 0
  campaign = 0
  next_campaign = 0
  setup_campaign()
  cam_ty = 0
  p_floor = 0
  py = 0
  spawn_y = 0
  obj_y = 0
  interact_need = 150
  relays_done = 0
  hum_state = 0
  hum_x = 0
  hum_z = 50
  hum_yaw = 180
  hum_speed = 0
  glass_broken = false
  shards = L{}
  smoke = L{}
  throwable = 0
  fire_rounds = 0
  proj = L{}
  bile_splats = L{}
  lure_t = 0
  lure_id = -1
  pipe_pickups = L{}
  bile_pickups = L{}
  fire_pickups = L{}
  racks = L{}
  music_volume(0.5)
  sfx_volume(0.9)
  setup_world_data()
  bots_init()
  best_survival = 0
  if save_exists("best_survival") then best_survival = load("best_survival") end
  primary_w = 0
  secondary_w = 3
  game_mode = 0
  music_track = 0
  new_best = false
  mag = L{30, 8, 40, 15, 6, 1, 1, 1, 1}
  swing_t = 0
  swing_dir = 1
  reserve = L{0, 0, 0, 0, 0}
  hp = 100
  weapon = 0
  -- world state the title backdrop reads before any mission has started
  power_on = false
  have_case = false
  radio_called = false
  heli_state = 0
  heli_y = 30
  heli_x = LZ_X
  heli_z = LZ_Z
  heli_yaw = 225
  heli_tilt = 0
  heli_spin = 41
  outro_t = 0
  mission_t = 0
  tracer_t = 0
  tracer_y = 0
  dead_t = 0
  surv_map = 0
  best_survival_mall = 0
  if save_exists("best_survival_mall") then best_survival_mall = load("best_survival_mall") end
  muzzle_t = 0
  kills = 0
  interact_t = 0
  finale_t = 0
  surv_t = 0
  surv_medal = 0
  pinned = false
  game_state = 3          -- 3 = menus (infected can't hurt anyone)
  lock_id = -1
  yaw = 0
  cam_tx = 0
  cam_tz = 0
  shake = 0
  enter_title()
end

function start_mission()
  app = APP_PLAY
  campaign = next_campaign
  if game_mode == 1 then campaign = surv_map end
  if loaded_map ~= campaign then
    if campaign == 1 then map_load("mall_col2.glb") else map_load("town6.glb") end
    loaded_map = campaign
  end
  show_player = true
  zombies = L{}
  blood = L{}
  acid = L{}
  rings = L{}
  kills = 0
  frame = 0
  game_state = 0         -- 0 playing, 1 extracted, 2 overrun
  paused = false
  dead_t = 0
  new_best = false
  message = ""
  message_t = 0
  prompt = ""
  shake = 0
  setup_world_data()
  reset_player()
  reset_bots()
  reset_throwables()
  reset_director()
  reset_storm()
  reset_ekg()
  cam_tx = px
  cam_tz = pz
  cam_ty = py
  update_camera()
  if campaign == 1 then
    if music_track ~= 3 then
      music_loop("mall_theme.wav")
      music_track = 3
    end
  elseif music_track ~= 2 then
    music_loop("storm_theme.wav")
    music_track = 2
  end
  if game_mode == 1 and campaign == 1 then
    say("Survive. The Maul is sealed - hold out.")
  elseif game_mode == 1 then
    say("Survive. Hold the park as long as you can.")
  elseif campaign == 1 then
    say("Wire 3 signal relays so the radio can reach the convoy.")
  else
    say("Restore the power and find the supply case.")
  end
end

function update()
  if app == APP_TITLE then
    update_title()
    return
  end
  if app == APP_LOADOUT then
    update_loadout()
    return
  end
  if app == APP_CREDITS then
    update_credits()
    return
  end

  -- extraction outro: the helicopter flies out, then the credits roll
  if game_state == 1 then
    frame = frame + 1
    update_storm()
    update_ekg()
    if message_t > 0 then message_t = message_t - 1 end
    if btnp(KEY_A) or btnp(KEY_START) then
      enter_credits()
      return
    end
    update_outro()
    update_infected()
    update_camera()
    return
  end

  if game_state ~= 0 then
    if btnp(KEY_A) and (game_state ~= 2 or dead_t > 70) then
      start_mission()
      return
    end
    if btnp(KEY_START) then
      enter_title()
      return
    end
  else
    if btnp(KEY_START) then paused = not paused end
    if paused and btnp(KEY_SELECT) then
      paused = false
      enter_title()
      return
    end
  end
  if paused then return end

  frame = frame + 1
  update_storm()
  update_ekg()
  if message_t > 0 then message_t = message_t - 1 end
  if shake > 0 then shake = shake - 0.5 end

  if game_state ~= 0 then
    if game_state == 2 then dead_t = dead_t + 1 end
    update_infected()
    update_camera()
    return
  end

  mission_t = mission_t + 1
  update_player()
  update_bots()
  update_infected()
  update_acid()
  update_alarms()
  if game_mode == 0 then update_objectives() else prompt = "" end
  update_throwable_pickups()
  update_throwables()
  update_director()
  update_camera()
end

function draw_top()
  if app == APP_TITLE then
    draw_title_top()
  elseif app == APP_LOADOUT then
    draw_loadout_top()
  elseif app == APP_CREDITS then
    draw_credits_top()
  else
    draw_game_top()
  end
end

function draw_bottom()
  if app == APP_TITLE then
    draw_title_bottom()
  elseif app == APP_LOADOUT then
    draw_loadout_bottom()
  elseif app == APP_CREDITS then
    draw_credits_bottom()
  else
    draw_game_bottom()
  end
end
