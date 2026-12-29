-- node 0 hosts; 1 finds the game on the network; 2 types the address; 3 uses the room code through the relay
dofile("tests/coop/node.lua")
local ROOM = os.getenv("ROOMFILE")
local function run(f, stop) for i = 1, f do step() usleep(16000) if stop and stop() then return true end end return not stop end
local function press(k) KEYS_ = {k} run(1) KEYS_ = {} run(2) end
local function must(ok, what) lua_print(("console %d: %s %s"):format(NODE, ok and "ok  " or "FAIL", what)) if not ok then os.exit(1) end end
if NODE > 0 then
  local f
  for i = 1, 200 do f = io.open(ROOM) if f then break end usleep(50000) end
  CODE = f:read("l")
end
keyboard = function() return NODE == 3 and CODE or "127.0.0.1" end
press(KEY_UP) press(KEY_A) press(KEY_DOWN) press(KEY_A)
if NODE == 0 then
  press(KEY_A)
  must(run(300, function() return #net_code() == 4 end), "room code " .. net_code())
  local f = io.open(ROOM .. ".tmp", "w") f:write(net_code(), "\n") f:close() os.rename(ROOM .. ".tmp", ROOM)
  must(run(900, function() return coop_guests == 3 end), "three guests connected")
  while coop_sel ~= 3 do press(KEY_R) end
  run(40)
  press(KEY_A)
else
  press(KEY_DOWN) press(KEY_A)
  if NODE == 1 then
    must(run(300, function() for t in pairs(PRINTS) do if t:find("^P0 +%d/4") then return true end end end), "found the game on the network")
    press(KEY_A)
  else
    press(KEY_UP) press(KEY_UP)
    must(run(3), "menu") press(KEY_A)
  end
  must(run(600, function() return coop_on and app == APP_COOP and PRINTS["READY UP"] end), "in the lobby")
end
must(run(1500, function() return app == APP_PLAY end), "match started")
math.randomseed(NODE)
run(600, function()
  if frame % 9 == 0 then KEYS_ = math.random() < 0.6 and {KEY_R} or {} PAD_X, PAD_Y = math.random() * 2 - 1, math.random() * 2 - 1 end
end)
must(coop_on and app == APP_PLAY and len(bots) == 3, "10 s of play, " .. len(bots) + 1 .. " Carriers, " .. len(zombies) .. " infected, time " .. mission_t)
if NODE == 0 then run(60) net_close() lua_print("console 0: gone") else must(run(700, function() return not coop_on end), "noticed the host is gone: " .. coop_error) end
