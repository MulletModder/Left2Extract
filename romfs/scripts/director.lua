-- LEFT2EXTRACT - the director (pacing), objectives, radio finale, car alarms, storm

-- find open ground at a distance from (cx, cz), preferring spots off-screen.
-- Sets spawn_x, spawn_y, spawn_z.
function find_spawn(cx, cz, min_d, max_d)
  if campaign == 1 then return find_spawn_mall() end
  spawn_y = 0
  fs_try = 0
  while fs_try < 14 do
    fs_a = rnd(360)
    fs_d = min_d + rnd(max_d - min_d)
    fs_x = cx + sin(fs_a) * fs_d
    fs_z = cz + cos(fs_a) * fs_d
    if open_ground(fs_x, 0, fs_z) and dist2d(px, pz, fs_x, fs_z) > 11 then
      spawn_x = fs_x
      spawn_z = fs_z
      return true
    end
    fs_try = fs_try + 1
  end
  return false
end

-- galleria: hordes pour out of the walkways, mostly on the player's storey
function find_spawn_mall()
  fm_try = 0
  while fm_try < 16 do
    fm_f = p_floor
    if rnd(1) < 0.3 then fm_f = clamp(p_floor + irnd(-1, 1), 0, 2) end
    fm_y = fm_f * FLOOR_H
    fm_x = rnd(24) - 12
    fm_z = rnd(30) - 15
    if fm_f == 0 and rnd(1) < 0.2 then fm_z = 17 + rnd(7) end
    if fm_f ~= p_floor or dist2d(px, pz, fm_x, fm_z) > 10 then
      if open_ground(fm_x, fm_y, fm_z) and on_escalator(fm_x, fm_y, fm_z) < 0 then
        spawn_x = fm_x
        spawn_y = fm_y
        spawn_z = fm_z
        return true
      end
    end
    fm_try = fm_try + 1
  end
  return false
end

function spawn_horde(count, cx, cz, min_d, max_d)
  if not find_spawn(cx, cz, min_d, max_d) then return end
  sh_bx = spawn_x
  sh_bz = spawn_z
  sh_n = 0
  while sh_n < count and len(zombies) < MAX_INFECTED do
    sh_x = sh_bx + rnd(4) - 2
    sh_z = sh_bz + rnd(4) - 2
    if not open_ground(sh_x, spawn_y, sh_z) then
      sh_x = sh_bx
      sh_z = sh_bz
    end
    spawn_infected(T_SHAMBLER, sh_x, sh_z, true)
    sh_n = sh_n + 1
  end
end

function spawn_special()
  if not find_spawn(px, pz, 14, 24) then return end
  sp_type = irnd(1, 3)
  if count_type(sp_type) > 0 then sp_type = 1 + (sp_type % 3) end
  if count_type(sp_type) > 0 then return end
  spawn_infected(sp_type, spawn_x, spawn_z, true)
end

function spawn_juggernaut()
  if count_type(T_JUGGERNAUT) > 0 then return end
  if find_spawn(px, pz, 18, 26) then spawn_infected(T_JUGGERNAUT, spawn_x, spawn_z, true) end
end

function trigger_alarm(ci)
  car_alarm[ci] = 720           -- 12 seconds of alarm
  if campaign == 1 then say("Store alarm! Here they come!") else say("Car alarm! Here they come!") end
  sfx("alarm.wav")
  alert_infected(cars[ci][0], cars[ci][1], 30)
  spawn_horde(14, cars[ci][0], cars[ci][1], 8, 16)
end

function update_alarms()
  ua_i = 0
  while ua_i < len(car_alarm) do
    if car_alarm[ua_i] > 0 then
      car_alarm[ua_i] = car_alarm[ua_i] - 1
      -- only audible when you're near it (and on its storey in the galleria)
      if car_alarm[ua_i] % 72 == 0 and car_alarm[ua_i] > 0 and dist2d(px, pz, cars[ua_i][0], cars[ua_i][1]) < 30 and abs(py - cars[ua_i][2]) < 2.5 then sfx("alarm.wav") end
      if car_alarm[ua_i] == 0 then car_alarm[ua_i] = -1 end      -- spent: each car only goes off once
    end
    ua_i = ua_i + 1
  end
end

function reset_director()
  dir_phase = 2          -- 0 build, 1 peak, 2 relax
  dir_t = 600
  intensity = 0
  trickle_t = 300
  horde_t = 2700
  special_t = 1200
  jugg_spawned = false
  -- objectives
  power_on = false
  have_case = false
  radio_called = false
  interact_t = 0
  finale_t = 0
  wave_t = 0
  relays_done = 0
  glass_broken = false
  shards = L{}
  smoke = L{}
  hum_state = 0          -- 0 none, 1 driving in, 2 spinning, 3 parked, 4 leaving
  hum_x = 0
  hum_z = 50
  hum_yaw = 180
  hum_speed = 0
  hum_t = 0
  heli_state = 0         -- 0 none, 1 descending, 2 landed
  heli_y = 30
  heli_x = LZ_X
  heli_z = LZ_Z
  heli_yaw = 225
  heli_tilt = 0
  heli_spin = 41
  heli_speed = 0
  outro_t = 0
  mission_t = 0
  next_zid = 0
  surv_t = 0
  surv_wave_t = 420
  surv_special_t = 1200
  surv_jugg_t = 7200
  surv_med_t = 2700
  surv_medal = 0
  -- wandering infected across town (not near the start)
  wn_count = 32
  if game_mode == 1 then wn_count = 10 end
  wn = 0
  while wn < wn_count do
    spawn_y = 0
    if campaign == 1 then
      -- shoppers who never left: on every storey, in the shops too
      spawn_y = irnd(0, 2) * FLOOR_H
      wx = rnd(40) - 20
      wz = rnd(48) - 24
    else
      wx = rnd(72) - 36
      wz = rnd(72) - 36
    end
    if open_ground(wx, spawn_y, wz) and dist2d(wx, wz, px, pz) > 14 and on_escalator(wx, spawn_y, wz) < 0 then
      spawn_infected(T_SHAMBLER, wx, wz, false)
    end
    wn = wn + 1
  end
end

function update_director()
  -- intensity rises when hurt or crowded, falls when it's quiet
  ud_near = 0
  ud_i = 0
  while ud_i < len(zombies) do
    ud_z = zombies[ud_i]
    if ud_z[ST] ~= S_IDLE and ud_z[ST] ~= S_DYING and dist2d(px, pz, ud_z[ZX], ud_z[ZZ]) < 10 then ud_near = ud_near + 1 end
    ud_i = ud_i + 1
  end
  if hurt_t == 11 then intensity = intensity + 0.08 end
  intensity = intensity + ud_near * 0.0004
  if ud_near == 0 then intensity = intensity - 0.002 end
  intensity = clamp(intensity, 0, 1)

  if game_mode == 1 then
    update_survival()
    return
  end
  if radio_called then
    update_finale()
    return
  end

  dir_t = dir_t - 1
  special_t = special_t - 1
  if dir_phase == 0 then
    trickle_t = trickle_t - 1
    horde_t = horde_t - 1
    if trickle_t <= 0 then
      if len(zombies) < MAX_INFECTED - 8 then spawn_horde(irnd(3, 5), px, pz, 16, 24) end
      trickle_t = irnd(240, 420)
    end
    if horde_t <= 0 then
      say("Horde incoming!")
      spawn_horde(irnd(16, 22), px, pz, 18, 26)
      horde_t = irnd(2700, 3600)
    end
    if special_t <= 0 then
      spawn_special()
      special_t = irnd(1200, 2000)
    end
    if intensity > 0.85 then
      dir_phase = 1
      dir_t = 600
    end
  elseif dir_phase == 1 then
    if ud_near == 0 or dir_t <= 0 then
      dir_phase = 2
      dir_t = irnd(720, 1080)
    end
  else
    if dir_t <= 0 then
      dir_phase = 0
      trickle_t = 120
    end
  end
end

function update_objectives()
  if campaign == 1 then
    update_mall_objectives()
    return
  end
  uo_switch = not power_on and dist2d(px, pz, SWITCH_X, SWITCH_Z) < 1.8
  uo_case = not have_case and dist2d(px, pz, CASE_X, CASE_Z) < 1.6
  uo_radio = not radio_called and dist2d(px, pz, RADIO_X, RADIO_Z) < 1.9
  prompt = ""
  if uo_case then
    prompt = "A: take the supply case"
    if btnp(KEY_A) then
      have_case = true
      sfx("objective.wav")
      say("Supply case secured.")
      spawn_horde(10, px, pz, 14, 22)
      after_objective()
    end
  end
  if uo_switch then
    prompt = "Hold A: restore power"
    interact_need = 150
    if btn(KEY_A) then
      interact_t = interact_t + 1
      if interact_t >= 150 then
        power_on = true
        interact_t = 0
        sfx("objective.wav")
        say("Power restored. The radio has juice.")
        spawn_horde(10, px, pz, 14, 22)
        after_objective()
      end
    else
      interact_t = 0
    end
  end
  if uo_radio then
    if power_on and have_case then
      prompt = "Hold A: call extraction"
      interact_need = 120
      if btn(KEY_A) then
        interact_t = interact_t + 1
        if interact_t % 40 == 1 then sfx("radio.wav") end
        if interact_t >= 120 then start_finale() end
      else
        interact_t = 0
      end
    else
      prompt = "Radio dead: need power + supply case"
    end
  end
  if not uo_switch and not uo_radio then interact_t = 0 end
end

function after_objective()
  if not jugg_spawned then
    jugg_spawned = true
    spawn_juggernaut()
  end
  if power_on and have_case then say("Radio's live. Get to the park (south-east)!") end
end

function start_finale()
  radio_called = true
  interact_t = 0
  finale_t = 90 * 60
  wave_t = 120
  special_t = 600
  jugg_finale = false
  sfx("objective.wav")
  if campaign == 1 then say("Convoy inbound! Hold out for 90 seconds!") else say("Extraction inbound! Hold out for 90 seconds!") end
  alert_infected(px, pz, 200)
  spawn_horde(16, px, pz, 16, 24)
end

function update_finale()
  if campaign == 1 then
    update_mall_finale()
    return
  end
  if heli_state == 0 then
    finale_t = finale_t - 1
    wave_t = wave_t - 1
    special_t = special_t - 1
    if wave_t <= 0 then
      spawn_horde(irnd(14, 20), px, pz, 16, 26)
      wave_t = 540
    end
    if special_t <= 0 then
      spawn_special()
      special_t = 900
    end
    if not jugg_finale and finale_t < 60 * 60 then
      jugg_finale = true
      spawn_juggernaut()
    end
    if finale_t <= 0 then
      heli_state = 1
      heli_y = 30
      say("Helicopter's coming down - GET TO THE LZ!")
    end
  else
    wave_t = wave_t - 1
    if wave_t <= 0 then
      spawn_horde(irnd(10, 14), px, pz, 16, 26)
      wave_t = 600
    end
    if heli_state == 1 then
      heli_y = heli_y - 0.1
      if heli_y <= 0 then
        heli_y = 0
        heli_state = 2
      end
    end
    if heli_state == 2 and dist2d(px, pz, LZ_X, LZ_Z) < 3.6 and not pinned then start_outro() end
  end
  if frame % 30 == 0 and heli_state > 0 then sfx("rotor.wav") end
end

-- the current goal for the HUD arrow and marker
function objective_target()
  obj_y = 0
  if campaign == 1 then return mall_objective() end
  if radio_called then return LZ_X, LZ_Z end
  if power_on and have_case then return RADIO_X, RADIO_Z end
  ot_d1 = 9999
  ot_d2 = 9999
  if not power_on then ot_d1 = dist2d(px, pz, SWITCH_X, SWITCH_Z) end
  if not have_case then ot_d2 = dist2d(px, pz, CASE_X, CASE_Z) end
  if ot_d1 < ot_d2 then return SWITCH_X, SWITCH_Z end
  return CASE_X, CASE_Z
end

function reset_storm()
  rain = L{}
  rn = 0
  while rn < 70 do
    add(rain, L{rnd(420), rnd(240), 7 + rnd(5)})
    rn = rn + 1
  end
  lightning_t = irnd(240, 600)
  flash_t = 0
  thunder_t = 0
end

function update_storm()
  us_i = 0
  while us_i < len(rain) do
    us_r = rain[us_i]
    if campaign == 1 then
      -- snow (galleria credits)
      us_r[1] = us_r[1] + us_r[2] * 0.12
      us_r[0] = us_r[0] + sin(frame * 2 + us_i * 40) * 0.4
    else
      us_r[1] = us_r[1] + us_r[2]
      us_r[0] = us_r[0] - us_r[2] * 0.3
    end
    if us_r[1] > 240 then
      us_r[1] = -10
      us_r[0] = rnd(440)
    end
    us_i = us_i + 1
  end
  lightning_t = lightning_t - 1
  if lightning_t <= 0 then
    flash_t = 10
    thunder_t = irnd(20, 60)
    lightning_t = irnd(420, 1200)
  end
  if flash_t > 0 then flash_t = flash_t - 1 end
  if thunder_t > 0 then
    thunder_t = thunder_t - 1
    if thunder_t == 0 and campaign == 0 then sfx("thunder.wav") end
  end
end

-- ---------------------------------------------------------------------------
-- SURVIVAL: endless, escalating. How long can you last?
-- Medals at 4:00 / 7:00 / 10:00.
MEDAL_1 = 14400
MEDAL_2 = 25200
MEDAL_3 = 36000

function update_survival()
  surv_t = surv_t + 1
  sv_min = surv_t / 3600
  surv_wave_t = surv_wave_t - 1
  if surv_wave_t <= 0 then
    spawn_horde(min(26, 8 + flr(sv_min * 4)), px, pz, 15, 24)
    surv_wave_t = max(300, 840 - flr(sv_min * 120))
  end
  surv_special_t = surv_special_t - 1
  if surv_special_t <= 0 then
    spawn_special()
    surv_special_t = max(420, 1500 - flr(sv_min * 240))
  end
  surv_jugg_t = surv_jugg_t - 1
  if surv_jugg_t <= 0 then
    spawn_juggernaut()
    surv_jugg_t = max(3600, 7200 - flr(sv_min * 600))
  end
  -- one used medkit and one adrenaline shot come back every 45 s
  surv_med_t = surv_med_t - 1
  if surv_med_t <= 0 then
    surv_med_t = 2700
    sm_i = 0
    sm_done = false
    while sm_i < len(medkits) do
      if not sm_done and medkits[sm_i][2] == 0 then
        medkits[sm_i][2] = 1
        sm_done = true
      end
      sm_i = sm_i + 1
    end
    sm_i = 0
    sm_done = false
    while sm_i < len(adren_pickups) do
      if not sm_done and adren_pickups[sm_i][2] == 0 then
        adren_pickups[sm_i][2] = 1
        sm_done = true
      end
      sm_i = sm_i + 1
    end
  end
  if surv_t == MEDAL_1 then
    surv_medal = 1
    sfx("objective.wav")
    say("BRONZE - 4:00 survived!")
  elseif surv_t == MEDAL_2 then
    surv_medal = 2
    sfx("objective.wav")
    say("SILVER - 7:00 survived!")
  elseif surv_t == MEDAL_3 then
    surv_medal = 3
    sfx("objective.wav")
    say("GOLD - 10:00. Legendary.")
  end
end

function end_survival()
  new_best = false
  if campaign == 1 then
    if surv_t > best_survival_mall then
      best_survival_mall = surv_t
      save("best_survival_mall", best_survival_mall)
      new_best = true
    end
  elseif surv_t > best_survival then
    best_survival = surv_t
    save("best_survival", best_survival)
    new_best = true
  end
  say("You lasted " .. fmt_time(surv_t))
end

function fmt_time(frames)
  ft_s = flr(frames / 60)
  ft_m = flr(ft_s / 60)
  ft_s = ft_s % 60
  if ft_s < 10 then return ft_m .. ":0" .. ft_s end
  return ft_m .. ":" .. ft_s
end

-- ---------------------------------------------------------------------------
-- OUTRO: the Carrier is aboard; the helicopter lifts off, turns for home and
-- flies out over Schmitts Creek while the infected swarm the empty pad.
function start_outro()
  game_state = 1
  outro_t = 0
  show_player = false
  lock_id = -1
  sfx("objective.wav")
  message_t = 0
end

function update_outro()
  if campaign == 1 then
    update_mall_outro()
    return
  end
  outro_t = outro_t + 1
  if outro_t % 24 == 0 then sfx("rotor.wav") end
  if outro_t < 50 then
    heli_spin = 41 + outro_t * 0.4                   -- spooling up
  elseif outro_t < 140 then
    heli_y = min(4.0, heli_y + 0.05)                  -- lift off
    heli_yaw = turn_toward(heli_yaw, 45, 2.2)         -- swing round toward the open country
  else
    heli_yaw = turn_toward(heli_yaw, 45, 2.2)
    heli_speed = min(0.45, heli_speed + 0.006)
    heli_x = heli_x + sin(heli_yaw) * heli_speed
    heli_z = heli_z + cos(heli_yaw) * heli_speed
    heli_y = min(18.0, heli_y + 0.07)
    heli_tilt = min(12, heli_tilt + 0.25)             -- nose down as it picks up speed
  end
  if outro_t >= 380 then enter_credits() end
end
