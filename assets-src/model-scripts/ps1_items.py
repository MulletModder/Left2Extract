# Left2Extract - PS1-style weapons, pickups and vehicles.
# Guns/melee: one part, origin at the grip, muzzle toward -Y (glTF +Z). Pickups: origin on the floor.
import sys, math
import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ps1 import *

def steel(c, r, base=0x3a3c40, hi=0x6a6e74):
    c.fill(r, base, noise=0.04); c.hline(c and r, .15, hi); c.shade(r, 1.1, .75, .8)
def wood(c, r, base=0x7a4a24):
    c.fill(r, base, noise=0.05)
    for v in np.linspace(0.05, 0.95, 7): c.hline(r, v + rng.random() * 0.04, hexf(base) * 0.75)
    c.shade(r, 1.1, .8, .85)
def poly(c, r, base=0x2c2e2a):
    c.fill(r, base, noise=0.07, grain=2); c.shade(r, 1.1, .8, .85)

def gun_canvas():
    c = Canvas(128, 64)
    for i in range(8):
        c.region('r%d' % i, (i % 4) * 32, (i // 4) * 32, 32, 32)
    return c

def B(p, c, r, ctr, half, rot=0.0): quadbox(p, r, c, ctr, half, rot)
def TUBE(p, c, r, y0, y1, rad, x=0, z=0, sides=6, rad2=None):
    loft(p, r, c, [(y0, rad, rad, x, z), (y1, rad2 or rad, rad2 or rad, x, z)], sides=sides, axis='y')

def carbine():
    c = gun_canvas(); reset(); part('gun')
    B('gun', c, 'r0', (0, -.12, .03), (.03, .21, .045))                     # receiver
    B('gun', c, 'r1', (0, -.46, .035), (.033, .15, .038))                   # handguard
    TUBE('gun', c, 'r2', -.6, -.86, .013, z=.04)                            # barrel
    TUBE('gun', c, 'r2', -.84, -.9, .02, z=.04)
    B('gun', c, 'r3', (0, -.02, -.1), (.025, .038, .09), 0)                 # magazine
    B('gun', c, 'r4', (0, .06, -.06), (.02, .03, .06))                      # grip
    B('gun', c, 'r4', (0, .2, .01), (.025, .12, .05))                        # stock
    TUBE('gun', c, 'r5', -.06, -.18, .024, z=.12, sides=6)                  # optic
    steel(c, 'r0'); c.rect('r0', .1, .4, .3, .5, 0x1a1a1a); c.rect('r0', .6, .9, .2, .3, 0x5a5e64)
    poly(c, 'r1'); [c.vline('r1', u, 0x1a1a18) for u in np.linspace(.1, .9, 6)]
    steel(c, 'r2', 0x2a2c2e); poly(c, 'r3', 0x2a2c26); [c.hline('r3', v, 0x1a1a16) for v in (.3, .6)]
    poly(c, 'r4', 0x26282a); steel(c, 'r5', 0x1a1a1c); c.rect('r5', .4, .6, .0, .2, 0xff3020)
    return finish('ps1_gun_carbine', c)

def shotgun():
    c = gun_canvas(); reset(); part('gun')
    B('gun', c, 'r0', (0, -.05, .02), (.032, .14, .05))
    TUBE('gun', c, 'r1', -.19, -.79, .022, z=.05, sides=8)
    TUBE('gun', c, 'r1', -.19, -.66, .016, z=.0)
    B('gun', c, 'r2', (0, -.38, 0), (.038, .1, .035))                       # pump
    B('gun', c, 'r3', (0, .09, -.07), (.022, .035, .06))
    B('gun', c, 'r3', (0, .24, -.035), (.029, .16, .055))
    steel(c, 'r0'); c.rect('r0', .3, .7, .3, .45, 0x1a1a1a)
    steel(c, 'r1', 0x2e3034)
    wood(c, 'r2', 0x6a3a1a); [c.vline('r2', u, 0x3a2010) for u in np.linspace(.15, .85, 5)]
    wood(c, 'r3'); c.rect('r3', .4, .9, .2, .5, 0xb02020)                   # shell holder
    return finish('ps1_gun_shotgun', c)

def smg():
    c = gun_canvas(); reset(); part('gun')
    B('gun', c, 'r0', (0, -.08, .03), (.03, .17, .05))
    TUBE('gun', c, 'r1', -.25, -.51, .032, z=.05, sides=8)
    B('gun', c, 'r2', (0, -.12, -.13), (.02, .03, .12))
    B('gun', c, 'r3', (0, .06, -.06), (.018, .025, .06))
    B('gun', c, 'r3', (0, -.22, -.05), (.018, .02, .055))
    B('gun', c, 'r4', (0, .22, .03), (.024, .12, .012))
    poly(c, 'r0', 0x2a2c28); c.rect('r0', .2, .5, .3, .45, 0x101010); c.rect('r0', .7, .8, .1, .2, 0x30ff60)
    steel(c, 'r1', 0x161618); poly(c, 'r2', 0x1e1e1e); poly(c, 'r3'); steel(c, 'r4', 0x5a5e62)
    return finish('ps1_gun_smg', c)

def pistol():
    c = gun_canvas(); reset(); part('gun')
    B('gun', c, 'r0', (0, -.07, .04), (.018, .095, .025))
    B('gun', c, 'r1', (0, -.05, .005), (.017, .08, .015))
    B('gun', c, 'r2', (0, 0, -.05), (.017, .027, .06))
    steel(c, 'r0', 0x2e3034); [c.vline('r0', u, 0x121212) for u in np.linspace(.6, .9, 4)]
    poly(c, 'r1'); poly(c, 'r2', 0x222420); c.dirt('r2', 0x3a3a36, .3, 1, .5)
    return finish('ps1_gun_pistol', c)

def revolver():
    c = gun_canvas(); reset(); part('gun')
    B('gun', c, 'r0', (0, -.03, .03), (.018, .06, .035))
    TUBE('gun', c, 'r1', -.015, -.07, .034, z=.03, sides=8)
    TUBE('gun', c, 'r2', -.07, -.31, .013, z=.05, sides=6)
    B('gun', c, 'r2', (0, -.2, .07), (.01, .11, .01))
    B('gun', c, 'r3', (0, .05, -.04), (.015, .03, .055))
    steel(c, 'r0', 0x8a8e94, 0xc8ccd0); steel(c, 'r1', 0x7a7e84, 0xb8bcc0)
    [c.vline('r1', u, 0x3a3c40) for u in np.linspace(0, 1, 7)]
    steel(c, 'r2', 0x8a8e94, 0xd0d4d8); wood(c, 'r3', 0x5a3018)
    return finish('ps1_gun_revolver', c)

def pan():
    c = gun_canvas(); reset(); part('gun')
    loft('gun', 'r0', c, [(-.27, .0, .0, 0, 0), (-.27, .15, .15, 0, 0), (-.57, .13, .13, 0, 0), (-.57, .0, .0, 0, 0)], sides=10, axis='y', cap0=False, cap1=False)
    # flatten the pan: rebuild as a shallow dish (rings along Z instead)
    PARTS['gun']['v'].clear(); PARTS['gun']['f'].clear(); PARTS['gun']['uv'].clear()
    loft('gun', 'r0', c, [(.035, .15, .15, 0, -.42), (.0, .13, .13, 0, -.42), (-.0, .0, .0, 0, -.42)], sides=10, cap0=True, cap1=False)
    B('gun', c, 'r1', (0, -.14, 0), (.015, .15, .01))
    B('gun', c, 'r2', (0, 0, 0), (.018, .08, .015))
    c.fill('r0', 0x2a2a2c, noise=0.08); c.rect('r0', 0, 1, 0, .35, 0x3e3e42); c.shade('r0', 1.1, .8, .85)
    steel(c, 'r1', 0x1a1a1a); wood(c, 'r2', 0x3a2818)
    return finish('ps1_melee_pan', c)

def knuckles():
    c = gun_canvas(); reset(); part('gun')
    for i in range(4):
        loft('gun', 'r0', c, [(-.06, .018, .018, -.045 + i * .03, 0), (-.04, .018, .018, -.045 + i * .03, 0)], sides=6, axis='y')
    B('gun', c, 'r1', (0, -.03, 0), (.065, .012, .015))
    B('gun', c, 'r1', (0, .02, 0), (.055, .01, .012))
    steel(c, 'r0', 0xa8acb2, 0xe0e4e8); steel(c, 'r1', 0x9a9ea4, 0xd8dce0)
    return finish('ps1_melee_knuckles', c)

def katana():
    c = gun_canvas(); reset(); part('gun')
    wedge('gun', 'r0', c, [(0, -.1, .018), (0, -.92, .01), (0, -.86, -.018)], [(0, 0), (1, 0), (1, 1)])
    wedge('gun', 'r0', c, [(0, -.1, .018), (0, -.86, -.018), (0, -.1, -.018)], [(0, 0), (1, 1), (0, 1)])
    wedge('gun', 'r0', c, [(0, -.1, .018), (0, -.86, -.018), (0, -.92, .01)], [(0, 0), (1, 1), (1, 0)])
    wedge('gun', 'r0', c, [(0, -.1, .018), (0, -.1, -.018), (0, -.86, -.018)], [(0, 0), (0, 1), (1, 1)])
    loft('gun', 'r1', c, [(-.095, .045, .045, 0, 0), (-.105, .045, .045, 0, 0)], sides=8, axis='y')
    B('gun', c, 'r2', (0, .04, 0), (.015, .13, .016))
    steel(c, 'r0', 0xb8bcc4, 0xf0f4f8); c.hline('r0', .2, 0xffffff)
    c.fill('r1', 0x8a7a3a); c.shade('r1', 1.1, .8, .9)
    c.fill('r2', 0x1a1a2a)
    for u in np.linspace(.05, .95, 8): c.vline('r2', u, 0x4a4a6a)
    return finish('ps1_melee_katana', c)

def axe():
    c = gun_canvas(); reset(); part('gun')
    B('gun', c, 'r0', (0, -.25, 0), (.017, .35, .02))
    wedge('gun', 'r1', c, [(-.015, -.52, .02), (-.015, -.64, .02), (-.015, -.66, .16), (-.015, -.5, .16)], [(0, 1), (1, 1), (1, 0), (0, 0)])
    wedge('gun', 'r1', c, [(.015, -.5, .16), (.015, -.66, .16), (.015, -.64, .02), (.015, -.52, .02)], [(0, 0), (1, 0), (1, 1), (0, 1)])
    wedge('gun', 'r1', c, [(-.015, -.5, .16), (-.015, -.66, .16), (.015, -.66, .16), (.015, -.5, .16)], [(0, 0), (1, 0), (1, .1), (0, .1)])
    B('gun', c, 'r2', (0, -.58, -.03), (.02, .05, .04))
    wood(c, 'r0', 0x8a5a2a); c.rect('r0', 0, 1, .85, 1, 0x1a1a1a)
    c.fill('r1', 0x8a2020, noise=0.08); c.rect('r1', 0, 1, 0, .25, 0xc8ccd0); c.shade('r1', 1.1, .85, 1)
    steel(c, 'r2', 0x6a1818)
    return finish('ps1_melee_axe', c)

# ---------------------------------------------------------------- pickups
def pk(name, fn):
    c = Canvas(64, 64)
    for i in range(4): c.region('r%d' % i, (i % 2) * 32, (i // 2) * 32, 32, 32)
    reset(); part('item'); fn(c); return finish('ps1_' + name, c)

def medkit(c):
    B('item', c, 'r0', (0, 0, .15), (.21, .07, .15)); B('item', c, 'r1', (0, 0, .31), (.09, .02, .015))
    c.fill('r0', 0xe0dcd0, noise=0.05); c.rect('r0', .35, .65, .25, .75, 0xc02020); c.rect('r0', .2, .8, .4, .6, 0xc02020)
    c.hline('r0', .1, 0x6a6a6a); c.shade('r0', 1.08, .8, 1); c.fill('r1', 0x222222)
def ammo(c):
    B('item', c, 'r0', (0, 0, .13), (.25, .13, .13)); B('item', c, 'r1', (0, 0, .28), (.06, .025, .02))
    c.fill('r0', 0x4a5a2a, noise=0.08); c.rect('r0', .2, .8, .4, .6, 0xe0c040); c.hline('r0', .12, 0x2a3418, 0, 1, 2)
    c.dirt('r0', 0x3a3a2a, .1, 2, .4); c.shade('r0', 1.08, .8, 1); c.fill('r1', 0x1c1d1f)
def adren(c):
    loft('item', 'r0', c, [(.2, .006, .006, 0, 0), (.18, .006, .006, 0, 0), (.17, .025, .025, 0, 0), (.0, .025, .025, 0, 0)], sides=8)
    c.fill('r0', 0xe8e8e0); c.rect('r0', 0, 1, 0, .12, 0x8a8a8a); c.rect('r0', 0, 1, .45, .7, 0xe08020); c.shade('r0', 1.1, .85, .85)
def pipebomb(c):
    loft('item', 'r0', c, [(-.12, .042, .042, .035, 0), (.12, .042, .042, .035, 0)], sides=8, axis='x')
    B('item', c, 'r1', (0, 0, .08), (.04, .02, .012))
    c.fill('r0', 0x6a6a6e, noise=0.06); c.rect('r0', 0, .12, 0, 1, 0x4a4a4e); c.rect('r0', .88, 1, 0, 1, 0x4a4a4e)
    c.rect('r0', .4, .6, 0, 1, 0x2a2a6a); c.shade('r0', 1.1, .8, .8)
    c.fill('r1', 0x2a2a2a); c.rect('r1', .6, .9, .2, .8, 0xff3020)
def bile(c):
    loft('item', 'r0', c, [(.23, .04, .04, 0, 0), (.2, .04, .04, 0, 0), (.17, .06, .06, 0, 0), (.0, .06, .06, 0, 0)], sides=8)
    c.fill('r0', 0x9ab030, noise=0.12); c.rect('r0', 0, 1, 0, .2, 0x3a3a3a); c.rect('r0', .3, .7, .45, .8, 0xd8d0b0)
    c.shade('r0', 1.1, .75, .8)
def fireammo(c):
    B('item', c, 'r0', (0, 0, .11), (.18, .11, .11))
    c.fill('r0', 0x8a2a10, noise=0.08); c.rect('r0', .3, .7, .3, .7, 0xffa020); c.rect('r0', .42, .58, .4, .6, 0xfff080)
    c.hline('r0', .1, 0x4a1408, 0, 1, 2); c.shade('r0', 1.08, .8, 1)
def radio(c):
    B('item', c, 'r0', (0, 0, .18), (.25, .15, .18))
    loft('item', 'r1', c, [(.9, .008, .008, .2, .08), (.36, .008, .008, .2, .08)], sides=4)
    c.fill('r0', 0x4a5040, noise=0.08); c.rect('r0', .15, .85, .2, .5, 0x1c1d1f); c.rect('r0', .2, .45, .25, .45, 0x30ff60)
    for u in (.25, .5, .75): c.rect('r0', u - .05, u + .05, .65, .8, 0x9a9a9a)
    c.shade('r0', 1.08, .8, 1); c.fill('r1', 0x1c1d1f)
def relay(c):
    B('item', c, 'r0', (0, 0, .25), (.2, .15, .25))
    loft('item', 'r1', c, [(.88, .02, .02, 0, 0), (.85, .045, .045, 0, 0), (.5, .03, .03, 0, 0)], sides=6)
    c.fill('r0', 0xc8b030, noise=0.06)
    for i in range(6): c.rect('r0', i / 6, i / 6 + .08, 0, .12, 0x1a1a1a)
    c.rect('r0', .2, .8, .25, .7, 0x2a2e32)
    for u in (.3, .5, .7): c.rect('r0', u - .04, u + .04, .35, .45, 0x40ff60)
    c.shade('r0', 1.08, .8, 1); c.fill('r1', 0x6a6e72); c.rect('r1', 0, 1, 0, .2, 0x40ff60)
def flare(c):
    loft('item', 'r0', c, [(-.11, .02, .02, .02, 0), (.11, .02, .02, .02, 0)], sides=6, axis='x')
    c.fill('r0', 0xd02020); c.rect('r0', .82, 1, 0, 1, 0xf0f0e0); c.shade('r0', 1.1, .8, .85)

# ---------------------------------------------------------------- vehicles
def humvee():
    c = Canvas(128, 128)
    c.region('body', 0, 0, 128, 48); c.region('hood', 0, 48, 64, 32); c.region('cab', 64, 48, 64, 32)
    c.region('wheel', 0, 80, 32, 32); c.region('grille', 32, 80, 64, 24); c.region('misc', 96, 80, 32, 32)
    reset(); part('body')
    loft('body', 'body', c, [(-2.3, 1.02, .4, 0, .95), (-2.0, 1.06, .42, 0, .95), (2.2, 1.06, .42, 0, .95), (2.3, 1.0, .38, 0, .95)], sides=8, axis='y', flat=1.0)
    loft('body', 'hood', c, [(-2.25, .98, .1, 0, 1.38), (-.7, 1.0, .12, 0, 1.42)], sides=8, axis='y', flat=1.0)
    loft('body', 'cab', c, [(-.7, .94, .36, 0, 1.7), (1.75, .98, .38, 0, 1.7)], sides=8, axis='y', flat=1.0)
    B('body', c, 'grille', (0, -2.33, .95), (1.08, .05, .3))
    for x in (-1.0, 1.0):
        for y in (-1.45, 1.45):
            loft('body', 'wheel', c, [(x - .22, .52, .52, .52, y), (x + .22, .52, .52, .52, y)], sides=10, axis='x')
    B('body', c, 'misc', (0, .6, 2.2), (.26, .26, .14)); TUBE('body', c, 'misc', .3, -.6, .05, z=2.3)
    c.camo('body', 0x6a6a4a, 0x4a4a32, 0x8a8460, 6); c.hline('body', .5, 0x2a2a20); c.shade('body', 1.1, .75, .9)
    c.rect('body', .62, .72, .35, .5, 0xe8e4d0)                              # star
    c.camo('hood', 0x6a6a4a, 0x4a4a32, 0x8a8460, 5); c.shade('hood', 1.1, .9, 1)
    c.fill('cab', 0x5e5e42, noise=0.06)
    for u0 in (0.05, 0.3, 0.55, 0.8): c.rect('cab', u0, u0 + .15, .15, .6, 0x2a3a44)  # windows
    c.shade('cab', 1.1, .8, .9)
    c.fill('wheel', 0x161616, noise=0.1); c.rect('wheel', 0, 1, .4, .6, 0x3a3a30)
    c.fill('grille', 0x1e1f1c); [c.vline('grille', u, 0x3a3a34, .3, .9) for u in np.linspace(.3, .7, 7)]
    c.rect('grille', .05, .2, .2, .5, 0xfff0c0); c.rect('grille', .8, .95, .2, .5, 0xfff0c0)
    c.fill('misc', 0x1e1f1c); c.shade('misc', 1.1, .8, 1)
    return finish('ps1_veh_humvee', c)

def heli():
    c = Canvas(128, 128)
    c.region('body', 0, 0, 128, 48); c.region('tail', 0, 48, 64, 24); c.region('glass', 64, 48, 64, 24)
    c.region('rotor', 0, 72, 64, 16); c.region('skid', 64, 72, 64, 16); c.region('misc', 0, 88, 32, 32)
    reset(); part('body'); part('rotor', (0, 3.05, -0.3), 'body')
    # note: rotor joint given in Blender coords is converted below, keep body-local values
    PARTS['rotor']['joint'] = Vector((0, -0.3, 3.05))
    loft('body', 'body', c, [(-2.0, .6, .6, 0, 1.6), (-1.6, .95, .9, 0, 1.65), (.8, 1.0, 1.0, 0, 1.7), (1.8, .5, .6, 0, 2.0)], sides=8, axis='y', flat=0.4)
    loft('body', 'glass', c, [(-2.5, .1, .1, 0, 1.4), (-2.3, .55, .6, 0, 1.5), (-1.7, .8, .8, 0, 1.6)], sides=8, axis='y')
    loft('body', 'tail', c, [(1.6, .35, .35, 0, 2.1), (6.2, .12, .18, 0, 2.5)], sides=6, axis='y')
    B('body', c, 'tail', (0, 6.1, 2.9), (.05, .5, .6))
    for x in (-1.1, 1.1):
        B('body', c, 'skid', (x, -.2, .08), (.04, 1.8, .04))
        for y in (-1.0, .8): B('body', c, 'skid', (x * .9, y, .4), (.03, .03, .33))
    for i in range(4):
        a = i * math.pi / 2 + .3
        B('rotor', c, 'rotor', (math.sin(a) * 2.4, -.3 + math.cos(a) * 2.4, 3.08), (.14, 2.4, .02), -a)
    B('body', c, 'misc', (0, -.3, 2.85), (.5, .8, .25))
    c.camo('body', 0x4a5440, 0x323a2a, 0x6a7058, 6); c.rect('body', .62, .8, .35, .9, 0x101210)   # open door
    c.rect('body', .3, .4, .35, .55, 0xe8e4d0); c.shade('body', 1.1, .75, .85)
    c.camo('tail', 0x4a5440, 0x323a2a, 0x6a7058, 4); c.shade('tail', 1.1, .8, .9)
    c.fill('glass', 0x2a3a44, noise=0.05); c.rect('glass', .3, .45, .2, .5, 0x6a8aa0); c.shade('glass', 1.1, .8, .9)
    c.fill('rotor', 0x1e1f1c); c.fill('skid', 0x1e1f1c); c.fill('misc', 0x2a2c28); c.shade('misc', 1.1, .8, 1)
    return finish('ps1_veh_heli', c)

if __name__ == '__main__':
    for f in (carbine, shotgun, smg, pistol, revolver, pan, knuckles, katana, axe): f()
    for n, f in (('item_medkit', medkit), ('item_ammo', ammo), ('item_adren', adren), ('item_pipebomb', pipebomb),
                 ('item_bile', bile), ('item_fireammo', fireammo), ('item_radio', radio), ('item_relay', relay), ('item_flare', flare)):
        pk(n, f)
    humvee(); heli()

def case(c):
    B('item', c, 'r0', (0, 0, .14), (.24, .08, .14)); B('item', c, 'r1', (0, 0, .3), (.07, .015, .02))
    c.fill('r0', 0x8a8e94, noise=0.04); c.hline('r0', .5, 0x3a3c40, 0, 1, 2); c.rect('r0', .1, .2, .3, .45, 0x2a2c30); c.rect('r0', .8, .9, .3, .45, 0x2a2c30)
    c.rect('r0', .4, .6, .62, .8, 0xd8c060); c.shade('r0', 1.1, .8, 1); c.fill('r1', 0x1a1a1a)
def alarm(c):
    B('item', c, 'r0', (0, 0, .2), (.12, .05, .12)); loft('item', 'r1', c, [(.34, .05, .05, 0, -.02), (.32, .06, .06, 0, -.02), (.28, .06, .06, 0, -.02)], sides=8)
    c.fill('r0', 0xc02020, noise=0.05); c.rect('r0', .2, .8, .3, .7, 0x6a1010); c.shade('r0', 1.1, .8, 1)
    c.fill('r1', 0xff6040); c.rect('r1', 0, 1, 0, .3, 0xffc0a0)

if __name__ == '__main__':
    pk('item_case', case); pk('item_alarm', alarm)
