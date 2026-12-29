-- LEFT2EXTRACT - end credits (rolls after the helicopter flies out)
-- Change CREDIT_AUTHOR to the name you want shown.

APP_CREDITS = 3
CREDIT_AUTHOR = "JCSUPERSTUD"

function enter_credits()
  app = APP_CREDITS
  credits_t = 0
  reset_storm()
  if music_track ~= 1 then
    music_loop("title_theme.wav")
    music_track = 1
  end
  credit_place = "SCHMITTS CREEK"
  credit_memory = "THE GOOD PEOPLE OF SCHMITTS CREEK"
  credit_crew = "THE PILOT"
  if campaign == 1 then
    credit_place = MALL_NAME
    credit_memory = "EVERY LAST-MINUTE SHOPPER"
    credit_crew = "THE HUMVEE CREW"
  end
  -- [text, style]  style 0 = name, 1 = heading, 2 = big title, 3 = blank
  credit_lines = L{
    L{"LEFT2EXTRACT", 2}, L{"", 3}, L{credit_place, 1}, L{"", 3}, L{"", 3},
    L{"A GAME BY", 1}, L{CREDIT_AUTHOR, 0}, L{"", 3},
    L{"DIRECTION & DESIGN", 1}, L{CREDIT_AUTHOR, 0}, L{"", 3},
    L{"PROGRAMMING", 1}, L{CREDIT_AUTHOR, 0}, L{"WITH CLAUDE", 0}, L{"", 3},
    L{"MODELS, MUSIC & SOUND", 1}, L{"NATIVE CITRO3D ENGINE", 0}, L{"", 3}, L{"", 3},
    L{"CAST", 1}, L{"", 3},
    L{"THE CARRIER", 0}, L{credit_crew, 0}, L{"", 3},
    L{"SHAMBLERS", 0}, L{"THE LEAPER", 0}, L{"THE BLOATER", 0}, L{"THE SCREAMER", 0}, L{"THE JUGGERNAUT", 0}, L{"", 3}, L{"", 3},
    L{"IN MEMORY OF", 1}, L{credit_memory, 0}, L{"", 3}, L{"", 3},
    L{"MISSION REPORT", 1},
    L{"INFECTED PUT DOWN  " .. kills, 0},
    L{"TIME ON THE GROUND  " .. fmt_time(mission_t), 0},
    L{"", 3}, L{"", 3}, L{"", 3},
    L{"THANKS FOR PLAYING", 2}
  }
end

function update_credits()
  credits_t = credits_t + 1
  frame = frame + 1
  update_storm()
  if credits_t > 30 and (btnp(KEY_A) or btnp(KEY_START) or btnp(KEY_B)) then
    sfx("back.wav")
    enter_title()
    return
  end
  -- back to the title once everything has scrolled past
  if credits_scroll_end() < -40 then enter_title() end
end

function credit_y(i)
  return 250 - credits_t * 0.55 + i * 20
end

function credits_scroll_end()
  return credit_y(len(credit_lines) - 1)
end

function draw_credits_top()
  cls(0x05070A)
  -- faint rain over black
  ct_i = 0
  while ct_i < len(rain) do
    ct_r = rain[ct_i]
    if campaign == 1 then
      circfill(ct_r[0], ct_r[1], 1 + (ct_i % 2), rgba(230, 236, 245, 150))
    else
      line(ct_r[0], ct_r[1], ct_r[0] - ct_r[2] * 0.3, ct_r[1] + ct_r[2] * 1.3, rgba(120, 140, 170, 60))
    end
    ct_i = ct_i + 1
  end
  ct_i = 0
  while ct_i < len(credit_lines) do
    ct_y = credit_y(ct_i)
    -- the last line stops in the middle of the screen
    if ct_i == len(credit_lines) - 1 then ct_y = max(ct_y, 108) end
    if ct_y > -30 and ct_y < 250 then
      ct_l = credit_lines[ct_i]
      if ct_l[1] == 2 then print_center(ct_l[0], 200, ct_y, 0xE8E0CC, 2.5)
      elseif ct_l[1] == 1 then print_center(ct_l[0], 200, ct_y, 0xE0402C, 1)
      elseif ct_l[1] == 0 then print_center(ct_l[0], 200, ct_y, 0xC8C0A8, 1.5) end
    end
    ct_i = ct_i + 1
  end
  -- letterbox bars
  rectfill(0, 0, 400, 14, 0x000000)
  rectfill(0, 226, 400, 14, 0x000000)
end

function draw_credits_bottom()
  cls(0x0A0C0F)
  print_center("EXTRACTED", 160, 40, 0x80FF90, 2)
  print_center(credit_place, 160, 70, 0xC8C0A8)
  print_center("Infected put down: " .. kills, 160, 110, 0xE8E0CC)
  print_center("Time on the ground: " .. fmt_time(mission_t), 160, 128, 0xE8E0CC)
  if credits_t % 60 < 40 then print_center("A: back to title", 160, 200, 0x6A747E) end
end
