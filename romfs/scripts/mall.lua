-- LEFT2EXTRACT - Campaign 2: HOLLOWBROOK GALLERIA
-- Christmas Eve. Install three signal relays across the galleria's storeys so the
-- military radio by the entrance can reach the convoy, then hold out until a
-- humvee smashes through the front doors to pull you out.

MALL_NAME = "THE MAUL"

function update_mall_objectives()
  prompt = ""
  mo_near = -1
  mo_i = 0
  while mo_i < len(relays) do
    mo_r = relays[mo_i]
    if mo_r[3] == 0 and dist2d(px, pz, mo_r[0], mo_r[2]) < 1.8 and abs(py - mo_r[1]) < 1.5 then mo_near = mo_i end
    mo_i = mo_i + 1
  end
  mo_radio = not radio_called and p_floor == 0 and dist2d(px, pz, GAL_RADIO_X, GAL_RADIO_Z) < 2.2
  if mo_near >= 0 then
    prompt = "Hold A: install signal relay"
    interact_need = 150
    if btn(KEY_A) then
      interact_t = interact_t + 1
      if interact_t % 45 == 1 then sfx("relay.wav") end
      if interact_t >= interact_need then
        relays[mo_near][3] = 1
        relays_done = relays_done + 1
        interact_t = 0
        sfx("objective.wav")
        if relays_done < 3 then
          say("Relay online (" .. relays_done .. "/3). They heard that!")
        else
          say("All relays online. Get to the radio by the entrance!")
        end
        alert_infected(px, pz, 30)
        spawn_horde(10, px, pz, 14, 22)
        if relays_done == 2 and not jugg_spawned then
          jugg_spawned = true
          spawn_juggernaut()
        end
      end
    else
      interact_t = 0
    end
  elseif mo_radio then
    if relays_done >= 3 then
      prompt = "Hold A: call the convoy"
      interact_need = 120
      if btn(KEY_A) then
        interact_t = interact_t + 1
        if interact_t % 40 == 1 then sfx("radio.wav") end
        if interact_t >= interact_need then start_finale() end
      else
        interact_t = 0
      end
    else
      prompt = "No signal - relays online " .. relays_done .. "/3"
    end
  else
    interact_t = 0
  end
end

-- current goal for the HUD marker: returns x, z and sets obj_y
function mall_objective()
  obj_y = 0
  if radio_called then
    if hum_state >= 3 then return hum_x, hum_z - 2.9 end
    return GAL_RADIO_X, GAL_RADIO_Z
  end
  if relays_done >= 3 then return GAL_RADIO_X, GAL_RADIO_Z end
  mob_best = 0
  mob_s = 99999
  mob_i = 0
  while mob_i < len(relays) do
    mob_r = relays[mob_i]
    if mob_r[3] == 0 then
      mob_sc = dist2d(px, pz, mob_r[0], mob_r[2]) + abs(py - mob_r[1]) * 6
      if mob_sc < mob_s then
        mob_s = mob_sc
        mob_best = mob_i
      end
    end
    mob_i = mob_i + 1
  end
  obj_y = relays[mob_best][1]
  return relays[mob_best][0], relays[mob_best][2]
end

function update_mall_finale()
  if hum_state == 0 then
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
      hum_state = 1
      hum_x = 0
      hum_z = 54
      hum_yaw = 180
      hum_speed = 0.3
      hum_t = 0
      say("Convoy's here - STAND CLEAR OF THE DOORS!")
    end
  else
    wave_t = wave_t - 1
    if wave_t <= 0 then
      spawn_horde(irnd(10, 14), px, pz, 16, 26)
      wave_t = 600
    end
    update_humvee()
    if hum_state == 3 and p_floor == 0 and dist2d(px, pz, hum_x, hum_z - 2.9) < 2.4 and not pinned then start_outro() end
  end
  update_debris()
end

-- the humvee: in through the car park, through the glass, handbrake 180, wait
function update_humvee()
  hum_t = hum_t + 1
  if hum_t % 24 == 0 then sfx("engine.wav") end
  if hum_state == 1 then
    hum_speed = min(0.6, hum_speed + 0.01)
    hum_z = hum_z - hum_speed
    if not glass_broken and hum_z < 28.6 then break_glass() end
    if hum_z <= 24 then
      hum_state = 2
      hum_t = 0
      sfx("skid.wav")
    end
  elseif hum_state == 2 then
    uh_k = min(1, hum_t / 42)
    uh_e = uh_k * uh_k * (3 - 2 * uh_k)
    hum_yaw = 180 + 180 * uh_e
    hum_z = hum_z - hum_speed * (1 - uh_k) * (1 - uh_k) * 1.05
    hum_x = hum_x + sin(uh_k * 180) * 0.06
    if hum_t % 3 == 0 then
      add(smoke, L{hum_x - sin(hum_yaw) * 1.6 + rnd(1) - 0.5, 0.4, hum_z - cos(hum_yaw) * 1.6 + rnd(1) - 0.5, 50})
    end
    if hum_t == 20 then sfx("skid.wav") end
    if hum_t >= 42 then
      hum_state = 3
      hum_yaw = 0
      hum_speed = 0
      shake = 6
      say("Rear doors are open - MOVE!")
    end
  end
  -- anything in the way gets run down
  if hum_state == 1 or hum_state == 2 then
    uh_i = 0
    while uh_i < len(zombies) do
      uh_z = zombies[uh_i]
      if uh_z[ST] ~= S_DYING and uh_z[ZY] < 1.5 and dist2d(uh_z[ZX], uh_z[ZZ], hum_x, hum_z) < 2.6 then
        uh_z[VX] = (uh_z[ZX] - hum_x) * 0.2
        uh_z[VZ] = -0.4
        damage_zombie(uh_z, 5000, 180, 0)
      end
      uh_i = uh_i + 1
    end
    if p_floor == 0 and dist2d(px, pz, hum_x, hum_z) < 2.4 and hurt_t == 0 then
      damage_player(25)
      knock_x = (px - hum_x) * 0.3
      knock_z = -0.5
    end
  end
end

function break_glass()
  glass_broken = true
  sfx("crash.wav")
  shake = 16
  bg_i = 0
  while bg_i < 30 do
    add(shards, L{rnd(12) - 6, 0.4 + rnd(3.2), 26.0, (rnd(2) - 1) * 0.12, rnd(0.12), -0.12 - rnd(0.25), 90 + irnd(0, 40)})
    bg_i = bg_i + 1
  end
end

function update_debris()
  ud_i = len(shards) - 1
  while ud_i >= 0 do
    ud_s = shards[ud_i]
    ud_s[0] = ud_s[0] + ud_s[3]
    ud_s[1] = ud_s[1] + ud_s[4]
    ud_s[2] = ud_s[2] + ud_s[5]
    ud_s[4] = ud_s[4] - 0.012
    if ud_s[1] < 0.05 then
      ud_s[1] = 0.05
      ud_s[3] = ud_s[3] * 0.4
      ud_s[5] = ud_s[5] * 0.4
      ud_s[4] = abs(ud_s[4]) * 0.3
    end
    ud_s[6] = ud_s[6] - 1
    if ud_s[6] <= 0 then del(shards, ud_i) end
    ud_i = ud_i - 1
  end
  ud_i = len(smoke) - 1
  while ud_i >= 0 do
    smoke[ud_i][1] = smoke[ud_i][1] + 0.02
    smoke[ud_i][3] = smoke[ud_i][3] - 1
    if smoke[ud_i][3] <= 0 then del(smoke, ud_i) end
    ud_i = ud_i - 1
  end
end

-- the outro: doors slam, the humvee floors it back out through the broken
-- entrance and away across the snowy car park while the dead give chase
function update_mall_outro()
  outro_t = outro_t + 1
  if outro_t % 20 == 0 then sfx("engine.wav") end
  if outro_t > 36 then
    hum_speed = min(0.45, hum_speed + 0.01)
    hum_z = hum_z + hum_speed
  end
  if outro_t == 37 then sfx("skid.wav") end
  if outro_t > 36 and outro_t % 4 == 0 and hum_z < 40 then add(smoke, L{hum_x + rnd(1.4) - 0.7, 0.3, hum_z - 2.4, 40}) end
  -- the horde chases the truck
  px = hum_x
  pz = hum_z - 3
  update_debris()
  if outro_t >= 380 then enter_credits() end
end

-- ----------------------------------------------------------------- drawing
function draw_mall_world()
  dm_vf = floor_of(cam_ty)
  -- storey shells up to the camera's storey; shop interiors only for the storey you're on
  -- (the ones below are hidden under the floor slab anyway). Each is one merged model.
  model_draw("m6_s0.glb", 0, 0, 0, 0, 0, 0, 1.0)
  if cam_tz > 14 then model_draw("m6_lot.glb", 0, 0, 0, 0, 0, 0, 1.0) end
  if dm_vf == 0 then model_draw("m6_i0.glb", 0, 0, 0, 0, 0, 0, 1.0) end
  if dm_vf >= 1 then model_draw("m6_s1.glb", 0, 0, 0, 0, 0, 0, 1.0) end
  if dm_vf == 1 then model_draw("m6_i1.glb", 0, 0, 0, 0, 0, 0, 1.0) end
  if dm_vf >= 2 then
    model_draw("m6_s2.glb", 0, 0, 0, 0, 0, 0, 1.0)
    model_draw("m6_i2.glb", 0, 0, 0, 0, 0, 0, 1.0)
  end
end

function draw_mall_objects()
  dmo_top = floor_of(cam_ty) * FLOOR_H + 1.5
  dmo_i = 0
  while dmo_i < len(relays) do
    dmo_r = relays[dmo_i]
    if dmo_r[1] <= dmo_top then
      model_draw("props_relay.glb", dmo_r[0], dmo_r[1], dmo_r[2], 0, 90, 0, 1.0)
      if dmo_r[3] == 1 then
        billboard("glow.png", dmo_r[0], dmo_r[1] + 2.4, dmo_r[2], 0.7, 0.7)
      elseif frame % 40 < 20 then
        billboard("glow_red.png", dmo_r[0], dmo_r[1] + 2.4, dmo_r[2], 0.8, 0.8)
      end
    end
    dmo_i = dmo_i + 1
  end
  model_draw("props_radio.glb", GAL_RADIO_X, 1.0, GAL_RADIO_Z, 0, 200, 0, 1.0)
  if relays_done >= 3 and not radio_called and frame % 30 < 15 then billboard("glow.png", GAL_RADIO_X, 1.7, GAL_RADIO_Z, 0.6, 0.6) end
  -- store alarms: a red box on the shop front - shoot it and the whole floor hears
  dmo_i = 0
  while dmo_i < len(cars) do
    dmo_c = cars[dmo_i]
    if dmo_c[2] <= dmo_top and dist2d(dmo_c[0], dmo_c[1], cam_tx, cam_tz) < 22 then
      dmo_ay = 0
      dmo_ox = 0
      dmo_oz = 0.08
      if dmo_c[0] >= 12.5 then
        dmo_ay = -90
        dmo_ox = -0.08
        dmo_oz = 0
      elseif dmo_c[0] <= -12.5 then
        dmo_ay = 90
        dmo_ox = 0.08
        dmo_oz = 0
      end
      model_draw("props_alarm.glb", dmo_c[0] + dmo_ox, dmo_c[2] + 1.5, dmo_c[1] + dmo_oz, 0, dmo_ay, 0, 1.0)
      if car_alarm[dmo_i] > 0 and frame % 24 < 12 then billboard("glow_red.png", dmo_c[0] + dmo_ox * 4, dmo_c[2] + 1.75, dmo_c[1] + dmo_oz * 4, 1.6, 1.6) end
    end
    dmo_i = dmo_i + 1
  end
  if hum_state > 0 then
    model_draw("humvee.glb", hum_x, 0, hum_z, 0, hum_yaw, 0, 1.0)
    if frame % 20 < 10 then billboard("glow.png", hum_x + sin(hum_yaw) * 0.45 - cos(hum_yaw) * 0.75, 2.3, hum_z + cos(hum_yaw) * 0.45 + sin(hum_yaw) * 0.75, 0.9, 0.9) end
    -- headlight glare
    billboard("glow.png", hum_x + sin(hum_yaw) * 2.8, 1.1, hum_z + cos(hum_yaw) * 2.8, 2.2, 1.0)
  end
  dmo_i = 0
  while dmo_i < len(shards) do
    billboard("glass.png", shards[dmo_i][0], shards[dmo_i][1], shards[dmo_i][2], 0.35, 0.35, frame * 23 + dmo_i * 40)
    dmo_i = dmo_i + 1
  end
  dmo_i = 0
  while dmo_i < len(smoke) do
    dmo_s = 1.2 + (50 - smoke[dmo_i][3]) * 0.05
    billboard("smoke.png", smoke[dmo_i][0], smoke[dmo_i][1], smoke[dmo_i][2], dmo_s, dmo_s)
    dmo_i = dmo_i + 1
  end
end

-- drawn after everything else so the glass is see-through
function draw_mall_glass()
  if not glass_broken then model_draw("m6_glass.glb", 0, 0, 0, 0, 0, 0, 1.0) end
end
