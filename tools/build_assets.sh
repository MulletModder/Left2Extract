#!/bin/bash
# Gather and convert every asset into romfs/
set -e
cd "$(dirname "$0")/.."   # repo root
MAPS=build/maps
R=romfs
rm -rf $R && mkdir -p $R/mdl $R/map/tex $R/spr $R/sfx $R/music $R/scripts $R/ui
# scripts: translate the original game logic, then add the runtime + native drawing patches
python3 tools/mk2lua.py $R/scripts game-src/3dsmaker/{game,world,player,infected,director,render,hud,menu,mall,credits,throwables,bots}.3dsm > /dev/null
sed -i 's/Christmas Eve. 3 storeys. Wire the relays./Midday. 3 storeys. Wire the relays./' $R/scripts/menu.lua
sed -i "s/An original game made with 3DS Maker/An original game by JCSuperstud - native build/; s/MADE IN 3DS MAKER/NATIVE CITRO3D ENGINE/" $R/scripts/*.lua
# lighting/atmosphere: daytime Maul, darker night town, level tracers, C-stick aim hook
sed -i 's/if campaign == 1 then fog(0x10141C, 20, 40) else fog(0x1A2230, 17, 34) end/if campaign == 1 then fog(0xB8C4CC, 26, 48) else fog(0x0A0E18, 14, 30) end/' $R/scripts/render.lua
sed -i 's/    cls(0x10141C)/    cls(0x9FC4E0)/; s/    cls(0x1A2230)/    cls(0x0A0E18)/' $R/scripts/render.lua
sed -i 's/tracer_y - 0.12, tracer\[3\]/tracer_y, tracer[3]/' $R/scripts/render.lua
python3 - "$R/scripts/player.lua" <<'PY'
import sys; p=sys.argv[1]; s=open(p).read()
a="  aim_yaw = yaw\n  if firing then"
assert a in s; s=s.replace(a,"  cstick_aim()\n"+a,1); open(p,'w').write(s)
PY
grep -q "fog(0xB8C4CC" $R/scripts/render.lua && grep -q "cls(0x9FC4E0)" $R/scripts/render.lua && grep -q "tracer_y, tracer\[3\]" $R/scripts/render.lua || { echo "SED FAILED"; exit 1; }

cp scripts/runtime.lua scripts/patches.lua scripts/coop.lua $R/scripts/
# models
python3 tools/conv.py $R/mdl assets-src/models/ps1_*.glb > /dev/null
# maps
python3 assets-src/maps/build_map.py $MAPS > /dev/null
cp $MAPS/*.l2w $MAPS/*.l2c $R/map/
cp $MAPS/tex/*.l2t $R/map/tex/
# sprites (RGBA8, padded to power-of-two, original size kept in the header)
python3 - <<'PY'
import sys, glob, os
sys.path.insert(0, 'tools'); from conv import write_tex
from PIL import Image
for f in glob.glob('assets-src/sprites/*.png'):
    n = os.path.splitext(os.path.basename(f))[0]
    write_tex(Image.open(f), f'romfs/spr/{n}.l2t', rgba8=True, pad=True)
for f in glob.glob('assets-src/art/*.png'):   # overrides (the new logo)
    n = os.path.splitext(os.path.basename(f))[0]
    if n in ('logo', 'icon_molotov'): write_tex(Image.open(f), f'romfs/spr/{n}.l2t', rgba8=True, pad=True)
    if n.startswith('poster_') and not n.endswith('_source'): write_tex(Image.open(f).convert('RGB'), f'romfs/spr/{n}.l2t', pad=True)
PY
sed -i 's/  spr("logo.png", 20, 18)/  spr("logo.png", 22, 8)/' $R/scripts/menu.lua
python3 tools/sfx_synth.py $R/sfx > /dev/null
python3 tools/music_synth.py $R/music > /dev/null
python3 tools/font.py
du -sh $R
