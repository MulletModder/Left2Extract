-- LEFT2EXTRACT - world data
-- Campaign 0: Schmitts Creek, a storm-soaked neighborhood (models/town6.glb).
-- The player is THE CARRIER, a masked operator streaming everything on a bodycam.
-- Campaign 1: Hollowbrook Galleria, a three-storey shopping centre at Christmas
--             (models/mall_col.glb for collision, mall_f0/f1/f2.glb drawn per storey).

MAP_HALF = 38.0
START_X = -27.0
START_Z = 31.5
SWITCH_X = -24.0
SWITCH_Z = -20.5
CASE_X = 27.0
CASE_Z = -21.0
RADIO_X = 16.0
RADIO_Z = 20.2
LZ_X = 27.0
LZ_Z = 28.0

-- Isometric camera: it sits south-east of the player looking north-west,
-- so "screen up" on the Circle Pad is world (-0.707, -0.707).
ISO_UX = -0.7071
ISO_UZ = -0.7071
ISO_RX = 0.7071
ISO_RZ = -0.7071
CAM_OX = 6.0
CAM_OY = 9.0
CAM_OZ = 6.0

MAX_INFECTED = 40

-- infected record fields: [type, x, z, hp, state, timer, yaw, anim, vx, vz, cooldown, flash, speed, detour, detour_angle]
ZT = 0
ZX = 1
ZZ = 2
HP = 3
ST = 4
TM = 5
YW = 6
AN = 7
VX = 8
VZ = 9
CD = 10
FL = 11
SP = 12
DT = 13
DA = 14
ID = 15
CX = 16          -- climb start x/z and landing x/z
CZ = 17
KX = 18
KZ = 19
CLIMB_TIME = 28
SX = 20          -- last progress checkpoint (stuck detection)
SZ = 21
CH = 22          -- height of the obstacle being climbed
CT = 23          -- total frames for this climb
ZY = 24          -- height (multi-storey maps)
ZVY = 25         -- vertical speed
TG = 27          -- which Carrier it hunts: -1 the player, 0-2 a bot

FLOOR_H = 4.5    -- storey height in the galleria
GAL_START_X = 0.0
GAL_START_Z = 23.0
GAL_RADIO_X = 9.4
GAL_RADIO_Z = 21.0

HEAL_TIME = 210          -- frames to apply a medkit (halved on adrenaline)
ADREN_TIME = 900         -- 15 s of adrenaline

-- infected types
T_SHAMBLER = 0
T_LEAPER = 1
T_BLOATER = 2
T_SCREAMER = 3
T_JUGGERNAUT = 4

-- infected states
S_IDLE = 0
S_CHASE = 1
S_SWING = 2
S_STAGGER = 3
S_CROUCH = 4
S_LEAP = 5
S_PIN = 6
S_SCREAM = 7
S_SLAM = 8
S_DYING = 9
S_CLIMB = 10

function setup_campaign()
  if campaign == 1 then
    map_hx = 22.0
    map_hz = 26.0
    floors = 3
    og_ray = 2.6          -- open-ground probes start below the slab above
    vault_ray = 3.6
    start_x = GAL_START_X
    start_y = 0.1
    start_z = GAL_START_Z
    start_yaw = 180
    -- escalators: [x, z at the bottom, z at the top, lower storey]
    esc = L{L{-10.0, 6.0, -3.0, 0}, L{10.0, -6.0, 3.0, 1}}
    -- shop doorways: [x, z, side] side 0 west front, 1 east, 2 north, 3 south (upper storeys)
    doors = L{L{-13.0, -14.0, 0}, L{-13.0, -6.0, 0}, L{-13.0, 6.0, 0}, L{-13.0, 14.0, 0}, L{13.0, -14.0, 1}, L{13.0, -6.0, 1}, L{13.0, 6.0, 1}, L{13.0, 14.0, 1}, L{-8.5, -16.0, 2}, L{0.0, -16.0, 2}, L{8.5, -16.0, 2}, L{-8.5, 16.0, 3}, L{0.0, 16.0, 3}, L{8.5, 16.0, 3}}
    -- signal relays: [x, y, z, installed]
    relays = L{L{-18.0, 0.0, -10.6, 0}, L{3.0, 4.5, -22.0, 0}, L{18.4, 9.0, -10.6, 0}}
    relay_names = L{"ELECTRONICS 1F", "MALL OFFICE 2F", "ROOF ACCESS 3F"}
  else
    map_hx = 38.0
    map_hz = 38.0
    floors = 1
    og_ray = 8.0
    vault_ray = 6.0
    start_x = START_X
    start_y = 0.1
    start_z = START_Z
    start_yaw = 135
    esc = L{}
    doors = L{}
    relays = L{}
  end
end

function setup_world_data()
  setup_campaign()
  if campaign == 1 then
    -- store alarms (jewellery and electronics windows): [x, z, y]
    cars = L{L{13.0, -10.0, 0.0}, L{-13.0, 10.0, 4.5}, L{0.0, -16.0, 9.0}, L{-13.0, -10.0, 9.0}, L{13.0, 10.0, 4.5}, L{-6.0, -16.0, 0.0}}
    car_alarm = L{0, 0, 0, 0, 0, 0}
    -- pickups: [x, z, cooldown, y]
    ammo_crates = L{L{3.0, 21.0, 0, 0.0}, L{16.0, 10.6, 0, 0.0}, L{10.0, -13.0, 0, 4.5}, L{-10.0, 13.0, 0, 4.5}, L{-10.0, -13.0, 0, 9.0}, L{11.5, 12.0, 0, 9.0}}
    -- first aid stations (wall cabinets) - a medkit on each
    medkits = L{L{-16.0, 25.5, 1, 0.0}, L{-12.65, 0.0, 1, 0.0}, L{12.65, 0.0, 1, 4.5}, L{4.4, -15.6, 1, 9.0}}
    adren_pickups = L{L{11.0, 9.0, 1, 0.0}, L{-9.0, -13.0, 1, 0.0}, L{12.0, -11.0, 1, 4.5}, L{0.0, 20.0, 1, 4.5}, L{-12.0, 0.0, 1, 9.0}, L{17.0, -20.0, 1, 9.0}}
  else
    -- parked cars: alarms go off when shot
    cars = L{L{2.6, -15.0, 0.0}, L{-2.6, 11.0, 0.0}, L{13.0, 2.6, 0.0}, L{-15.0, -2.6, 0.0}, L{2.6, 31.0, 0.0}, L{-29.0, 2.6, 0.0}, L{30.0, -2.6, 0.0}, L{-2.6, -29.0, 0.0}}
    car_alarm = L{0, 0, 0, 0, 0, 0, 0, 0}
    -- pickups: [x, z, cooldown, y]
    ammo_crates = L{L{-24.0, 29.0, 0, 0.0}, L{-6.8, -18.0, 0, 0.0}, L{20.0, -18.0, 0, 0.0}, L{8.0, 8.0, 0, 0.0}, L{18.5, 22.5, 0, 0.0}, L{-20.0, -7.0, 0, 0.0}}
    medkits = L{L{-22.0, 30.5, 1, 0.0}, L{-8.0, -24.0, 1, 0.0}, L{24.0, -16.0, 1, 0.0}, L{30.0, 32.0, 1, 0.0}}
    adren_pickups = L{L{-20.0, 26.0, 1, 0.0}, L{-10.0, -20.0, 1, 0.0}, L{22.0, -26.0, 1, 0.0}, L{6.0, -8.0, 1, 0.0}, L{24.0, 19.0, 1, 0.0}, L{-22.0, -31.0, 1, 0.0}}
  end
  -- weapons
  -- 0-2 primaries, 3-4 sidearms (sidearms never run out of reserve ammo)
  -- 5-8 are melee sidearms: one swing hits everything inside the arc (W_ARC degrees)
  W_NAME = L{"CARBINE", "SHOTGUN", "SMG", "PISTOL", "REVOLVER", "FRYING PAN", "BRASS KNUCKLES", "KATANA", "FIRE AXE"}
  W_DMG = L{30, 20, 15, 22, 80, 70, 40, 130, 160}
  W_CD = L{7, 44, 4, 12, 30, 28, 13, 30, 42}
  W_MAG = L{30, 8, 40, 15, 6, 1, 1, 1, 1}
  W_RES = L{120, 32, 200, 0, 0, 0, 0, 0, 0}
  W_RANGE = L{17.0, 10.0, 14.0, 15.0, 19.0, 2.0, 1.45, 2.45, 2.3}
  W_RELOAD = L{100, 130, 90, 60, 110, 0, 0, 0, 0}
  W_SFX = L{"rifle.wav", "shotgun.wav", "smg.wav", "pistol.wav", "revolver.wav", "clang.wav", "punch.wav", "slash.wav", "chop.wav"}
  W_ARC = L{0, 0, 0, 0, 0, 110, 70, 130, 150}
  W_PUSH = L{0, 0, 0, 0, 0, 0.35, 0.18, 0.12, 0.22}
  -- each gun's muzzle in the Carrier's torso space [right, up, forward] (matches carrier_arms*.glb)
  W_MZ = L{L{0.06, 0.42, 0.98}, L{0.06, 0.435, 1.03}, L{0.06, 0.44, 0.81}, L{0.03, 0.40, 0.63}, L{0.03, 0.415, 0.74}, L{0.3, 0.5, 0.5}, L{0.13, 0.46, 0.45}, L{0.3, 0.5, 0.8}, L{0.3, 0.6, 0.6}}
  W_ARMS = L{"carrier_arms0.glb", "carrier_arms1.glb", "carrier_arms2.glb", "carrier_arms3.glb", "carrier_arms4.glb", "carrier_arms5.glb", "carrier_arms6.glb", "carrier_arms7.glb", "carrier_arms8.glb"}
  W_ARMS_SHOVE = L{"carrier_arms0_shove.glb", "carrier_arms1_shove.glb", "carrier_arms2_shove.glb", "carrier_arms3_shove.glb", "carrier_arms4_shove.glb", "carrier_arms5.glb", "carrier_arms6.glb", "carrier_arms7.glb", "carrier_arms8.glb"}
  W_GUN = L{"gun_0.glb", "gun_1.glb", "gun_2.glb", "gun_3.glb", "gun_4.glb", "gun_5.glb", "gun_6.glb", "gun_7.glb", "gun_8.glb"}
  -- per-type stats
  Z_HP = L{55, 140, 70, 90, 3000}
  Z_SPEED = L{0.058, 0.095, 0.04, 0.035, 0.08}
  Z_RADIUS = L{0.32, 0.3, 0.55, 0.3, 0.8}
  Z_HEIGHT = L{1.5, 1.3, 1.7, 1.8, 2.8}   -- capsule height must exceed its diameter
end

function wrap180(a)
  while a > 180 do a = a - 360 end
  while a < -180 do a = a + 360 end
  return a
end

function turn_toward(cur, target, max_step)
  tt_d = wrap180(target - cur)
  if tt_d > max_step then tt_d = max_step end
  if tt_d < -max_step then tt_d = -max_step end
  return wrap180(cur + tt_d)
end

-- true if (x, y, z) is open floor at height y (not inside a house, car,
-- counter or other solid, and not over a drop)
function open_ground(x, y, z)
  if abs(x) > map_hx - 1 or abs(z) > map_hz - 1 then return false end
  og_hit, og_x, og_y, og_z, og_d = map_raycast(x, y + og_ray, z, 0, -1, 0, og_ray + 1.0)
  if not og_hit then return campaign == 0 end
  if og_y > y + 0.3 then return false end
  if og_y < y - 0.4 then return false end
  if campaign == 1 then
    -- inside a wall or a column? (the downward probe starts inside those)
    og_h2, og_a, og_b, og_c, og_d2 = map_raycast(x - 0.7, y + 1.0, z, 1, 0, 0, 1.4)
    if og_h2 then return false end
    og_h2, og_a, og_b, og_c, og_d2 = map_raycast(x, y + 1.0, z - 0.7, 0, 0, 1, 1.4)
    if og_h2 then return false end
  end
  return true
end

-- which storey a height belongs to
function floor_of(y)
  if campaign ~= 1 then return 0 end
  return clamp(flr((y + 1.2) / FLOOR_H), 0, 2)
end

-- galleria: the walkway ring round the atrium (plus the ground-floor lobby)
function in_ring(x, z, f)
  if abs(x) < 13 and abs(z) < 16 then return true end
  if f == 0 and abs(x) < 13 and z >= 16 then return true end
  return false
end

-- index of the escalator a point is standing on (-1 if none)
function on_escalator(x, y, z)
  oe_i = 0
  while oe_i < len(esc) do
    oe_e = esc[oe_i]
    if abs(x - oe_e[0]) < 1.1 and z > min(oe_e[1], oe_e[2]) - 0.7 and z < max(oe_e[1], oe_e[2]) + 0.7 then
      -- and at the height the ramp has here (not under it, not on the floor above)
      oe_t = clamp((z - oe_e[1]) / (oe_e[2] - oe_e[1]), 0, 1)
      if abs(y - (oe_e[3] + oe_t) * FLOOR_H) < 1.2 then return oe_i end
    end
    oe_i = oe_i + 1
  end
  return -1
end

function say(text)
  message = upper(text)
  message_t = 240
end

-- how far a capsule could actually move from (x, y, z) along (dx, dz):
-- map_collide is reliable against thin walls and railings, unlike rays
function probe_move(x, y, z, dx, dz, dist, r)
  pm_x, pm_y, pm_z, pm_g, pm_w, pm_c = map_collide(x, y, z, dx * dist, 0, dz * dist, r, max(1.2, r * 2 + 0.3))
  return (pm_x - x) * dx + (pm_z - z) * dz
end
