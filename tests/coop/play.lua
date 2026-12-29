-- co-op scenarios. usage: play.lua <mode 0-3> <delay> <jitter> <loss%> [seed]
local MODE, D, J, LOSS, SEED = tonumber(ARGS[1] or 1), tonumber(ARGS[2] or 3), tonumber(ARGS[3] or 2), tonumber(ARGS[4] or 0), tonumber(ARGS[5] or 1)
local G = 3                         -- guests
local n = 0
local fails = 0
local function check(ok, what, ...)
  print((ok and "  ok   " or "  FAIL ") .. what:format(...))
  if not ok then fails = fails + 1 end
end
for i = 0, G do new(i) node(i, "math.randomseed(" .. SEED * 10 + i .. ")") end
local each                          -- called every frame
local function run(f, stop)
  for k = 1, f do
    n = n + 1
    tick()
    if each then each() end
    for i = 0, G do node(i, "step()") end
    if stop and stop() then return k end
  end
  return not stop and f or nil
end
local function press(i, k) node(i, "keys(" .. k .. ")") run(1) node(i, "keys()") run(2) end
local function all(i0, code) for i = i0, G do if not node(i, "return " .. code) then return false end end return true end
net(D, J, LOSS)

print(("mode %d, delay %d-%d frames, loss %d%%"):format(MODE, D, D + J, LOSS))
-- title -> CO-OP -> local -> host / join
for i = 0, G do
  press(i, "KEY_UP")
  press(i, "KEY_A")
  assert(node(i, "return app == APP_COOP"), "co-op menu did not open")
  press(i, "KEY_A")
  if i == 0 then press(0, "KEY_A") else press(i, "KEY_DOWN") press(i, "KEY_A") run(3) press(i, "KEY_A") end
end
check(run(300, function() return all(1, "coop_on and coop_role == 2") and node(0, "return coop_guests") == G end), "%d guests joined the lobby", G)
for i = 1, G do if i % 2 == 1 then press(i, "KEY_DOWN") end press(i, "KEY_A") end
while node(0, "return coop_sel") ~= MODE do press(0, "KEY_R") end
run(60)
check(node(2, "return coop_sel") == MODE, "guests see the chosen mission")
press(0, "KEY_A")
check(run(600, function() return all(0, "app == APP_PLAY") end), "everyone loaded and started")
run(60)
check(node(0, "return len(bots)") == G and all(1, "len(bots) == 3"), "four Carriers on every console")
check(node(1, "return weapon") == 1 and node(2, "return weapon") == 0, "guests got the kit they picked")

-- walking: what a guest sees of himself has to agree with the host
node(0, "GODS = true local d = damage_player function damage_player(a) if not GODS then d(a) end end")
local worst, sum, cnt = 0, 0, 0
each = function()
  for i = 1, G do
    local a = n * 0.02 + i * 2
    node(i, ("PAD_X, PAD_Y = %f, %f"):format(math.sin(a), math.cos(a * 0.7)))
  end
end
for k = 1, 90 do
  run(10)
  for i = 1, G do
    local x, y, z = node(i, "return px, py, pz")
    local hx, hy, hz = node(0, ("local b = bots[%d] return b[B_X], b[B_Y], b[B_Z]"):format(i - 1))
    local d = math.sqrt((x - hx) ^ 2 + (z - hz) ^ 2)
    worst, sum, cnt = math.max(worst, d), sum + d, cnt + 1
  end
end
each = nil
for i = 1, G do node(i, "PAD_X, PAD_Y = 0, 0") end
run(60)
local still = 0
for i = 1, G do
  local x, z = node(i, "return px, pz")
  local hx, hz = node(0, ("local b = bots[%d] return b[B_X], b[B_Z]"):format(i - 1))
  still = math.max(still, math.sqrt((x - hx) ^ 2 + (z - hz) ^ 2))
end
-- a guest is ahead of the host by the trip there plus the host's queue: 0.1 m a frame
check(sum / cnt < 0.1 * (D + J + 6), "moving: guest ahead of host by %.2f m on average, %.2f at most", sum / cnt, worst)
check(still < 0.1, "standing still: %.3f m apart", still)
local zh = node(0, "local n = 0 for i = 0, len(zombies) - 1 do if dist2d(zombies[i][ZX], zombies[i][ZZ], bots[0][B_X], bots[0][B_Z]) < 28 then n = n + 1 end end return n")
local zg = node(1, "local n = 0 for i = 0, len(zombies) - 1 do if dist2d(zombies[i][ZX], zombies[i][ZZ], px, pz) < 28 then n = n + 1 end end return n")
check(math.abs(zh - zg) <= 2, "infected near a guest: host %d, guest %d", zh, zg)

-- back to the start, on open floor
local function gather()
  node(0, "local x, z = start_x, start_z if game_mode == 1 and campaign == 0 then x, z = 21, 24 end PLACE(-1, x, 0.1, z) for i = 0, 2 do PLACE(i, x + i - 1, 0.1, z - 1) end")
  run(40)
end
gather()
-- shooting: a guest kills something and everyone hears about it
node(0, "for i = len(zombies) - 1, 0, -1 do del(zombies, i) end local b = bots[1] spawn_y = floor_of(b[B_Y]) * FLOOR_H spawn_infected(T_SHAMBLER, b[B_X] + 3, b[B_Z], true)")
local k0 = node(2, "return my_kills")
node(2, "keys(KEY_R, KEY_L)")
check(run(400, function() return node(2, "return my_kills") > k0 end), "guest 2 shot an infected")
node(2, "keys()")
check(node(2, "return SNDS['rifle.wav'] or 0") > 0, "guest heard his own gun")
check(node(2, "return mag[0]") < 30, "guest ammo went down")

gather()
-- a Leaper pins a guest, a teammate shoves it off
node(0, "for i = len(zombies) - 1, 0, -1 do del(zombies, i) end local b = bots[0] spawn_y = floor_of(b[B_Y]) * FLOOR_H spawn_infected(T_LEAPER, b[B_X] - 4, b[B_Z], true)")
check(run(900, function() return node(1, "return pinned") end), "a Leaper pinned guest 1")
press(1, "KEY_B")
check(run(120, function() return not node(1, "return pinned") end), "he shoved it off")

-- down, revive
node(0, "GODS = false for i = len(zombies) - 1, 0, -1 do del(zombies, i) end")
each = function() node(0, "for i = len(zombies) - 1, 0, -1 do del(zombies, i) end") end
node(0, "HURT(0, 500)")
check(run(120, function() return node(1, "return down_state") == 1 end), "guest 1 went down")
check(node(0, "return game_state") == 0, "the match goes on")
node(0, "PLACE(1, get_pos(0))")
run(40)
node(2, "keys(KEY_A)")
check(run(60, function() return tostring(node(2, "return prompt")):find("revive P1") end), "guest 2 is asked to revive P1")
check(run(300, function() return node(1, "return down_state") == 0 end), "guest 1 is up again with %d health", node(1, "return hp"))
node(2, "keys()")
-- the host goes down too, and bleeds out; the match has to survive that
node(0, "HURT(-1, 500)")
run(1900)
check(node(0, "return down_state") == 2 and node(0, "return game_state") == 0, "host died, match still running")
check(run(2900, function() return node(0, "return down_state") == 0 end), "host rejoined")

-- the objectives, done by guests (campaigns)
if MODE < 2 then
  local function go(who, x, y, z) node(0, ("PLACE(%d, %f, %f, %f)"):format(who - 1, x, y, z)) end
  if MODE == 1 then
    for r = 0, 2 do
      local g = 1 + r
      local x, y, z = node(0, ("return relays[%d][0], relays[%d][1], relays[%d][2]"):format(r, r, r))
      go(g, x + 0.8, y + 0.1, z + 0.8) run(30)
      node(g, "keys(KEY_A)")
      check(run(400, function() return node(0, "return relays_done") == r + 1 end), "guest %d installed relay %d", g, r + 1)
      node(g, "keys()")
    end
    go(1, node(0, "return GAL_RADIO_X, 0.1, GAL_RADIO_Z + 1"))
  else
    go(1, node(0, "return CASE_X, 0.1, CASE_Z + 1.2")) run(40) press(1, "KEY_A")
    check(run(60, function() return node(0, "return have_case") end), "guest 1 took the supply case")
    go(2, node(0, "return SWITCH_X, 0.1, SWITCH_Z + 1.2")) run(40) node(2, "keys(KEY_A)")
    check(run(400, function() return node(0, "return power_on") end), "guest 2 restored the power")
    node(2, "keys()")
    go(1, node(0, "return RADIO_X, 0.1, RADIO_Z + 1"))
  end
  run(40) press(1, "KEY_A")
  check(run(60, function() return node(3, "return radio_called") end), "guest 1 called for extraction, guest 3 sees it")
  node(0, "GODS = true")
  each = function() if n % 20 == 0 then node(0, "for i = len(zombies) - 1, 12, -1 do del(zombies, i) end") end end
  run(60) node(0, "finale_t = 120")
  check(run(1200, function() return node(0, "return heli_state == 2 or hum_state == 3") end), "the ride arrived")
  if MODE == 1 then check(all(0, "glass_broken"), "the entrance glass is broken everywhere") end
  local x, z = node(0, "if campaign == 1 then return hum_x, hum_z - 2.9 end return LZ_X, LZ_Z")
  local bx = MODE == 1 and 0 or 2.6
  for w = 1, 3 do go(w, x + bx + (w - 2) * 0.5, 0.1, z) end
  run(60)
    check(node(0, "return game_state") == 0 and node(2, "return PRINTS['WAITING FOR THE WHOLE SQUAD']"), "it waits for the whole squad")
  go(0, x + bx, 0.1, z + 0.5)
  check(run(200, function() return all(0, "game_state == 1") end), "everyone boarded")
  each = nil
  check(run(900, function() return all(0, "app == APP_CREDITS") end), "credits on every console")
  run(60)
  press(0, "KEY_A")
  check(run(200, function() return all(0, "app == APP_COOP and coop_page == 3") end), "all back in the lobby")
  press(0, "KEY_A")
  check(run(600, function() return all(0, "app == APP_PLAY") end), "second match started")
else
  each = nil
end
run(200)
-- everybody down ends it, the host restarts
node(0, "GODS = false HURT(-1, 500) for i = 0, 2 do HURT(i, 500) end")
check(run(120, function() return all(0, "game_state == 2") end), "squad wiped: every console shows it")
run(120)
press(0, "KEY_A")
check(run(700, function() return all(0, "app == APP_PLAY and game_state == 0 and hp > 0") end), "restarted for everyone")
-- someone leaves, a bot takes over, he comes back
run(120)
press(3, "KEY_START") press(3, "KEY_SELECT")
run(60)
check(node(0, "return coop_guests") == 2 and node(0, "return len(bots)") == 3, "guest 3 left, a bot took over")
check(node(3, "return app == APP_TITLE and not coop_on"), "guest 3 is at the title")
run(300)
press(3, "KEY_UP") press(3, "KEY_A") press(3, "KEY_A") press(3, "KEY_DOWN") press(3, "KEY_A") run(3) press(3, "KEY_A")
check(run(900, function() return node(3, "return app == APP_PLAY and len(bots) == 3 and hp > 0") end), "guest 3 rejoined mid-match")
run(100)
check(node(0, "return HUMAN(2)"), "and has his Carrier back")
-- heavy fight: random buttons from everyone, watching traffic
for i = 0, 3 do traffic(i) end
each = function()
  if n % 7 == 0 then
    for i = 0, G do
      node(i, [[local k = {} for _, b in ipairs{KEY_B, KEY_X, KEY_Y, KEY_L, KEY_UP, KEY_RIGHT, KEY_DOWN} do if math.random() < 0.1 then k[#k + 1] = b end end
        if math.random() < 0.6 then k[#k + 1] = KEY_R end KEYS_ = k PAD_X, PAD_Y = math.random() * 2 - 1, math.random() * 2 - 1]])
    end
  end
  if n % 400 == 0 then node(0, "if app == APP_PLAY and game_state == 0 then spawn_horde(20, px, pz, 14, 22) end") end
  if n % 900 == 0 then node(0, "for i = -1, 2 do THROW(i, irnd(1, 3)) end") end
  if n % 600 == 0 and node(0, "return game_state") == 2 then node(0, "keys(KEY_A)") end
end
local f0 = n
run(5400)
local b, p, big = traffic(0)
local ub = traffic(1)
check(true, "90 s of fighting: host sends %.0f KB/s in total, a guest %.1f KB/s, biggest packet %d bytes", b / 90 / 1000, ub / 90 / 1000, big)
-- the host pulls the plug
each = nil
for i = 0, G do node(i, "keys() PAD_X, PAD_Y = 0, 0") end
node(0, "NET = 0 update = function() end draw_top = update draw_bottom = update")
check(run(700, function() return all(1, "not coop_on") end), "host vanished: guests are back at the menu")
print(fails == 0 and "PASSED" or fails .. " FAILED")
if fails > 0 then os.exit(1) end
