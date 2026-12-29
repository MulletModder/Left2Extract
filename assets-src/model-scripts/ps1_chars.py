# Left2Extract - PS1-style characters: The Carrier and the infected.
# Shared rigid skeleton: pelvis > torso > head, upperarm/forearm/hand _L/_R, thigh/shin/foot _L/_R.
# Blender Z-up, facing -Y; the character's right side is -X.
import sys
import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ps1 import *

def layout(c):
    c.region('head', 0, 0, 64, 32);   c.region('torso', 64, 0, 64, 40)
    c.region('pelvis', 64, 40, 64, 14); c.region('uarm', 0, 32, 32, 20)
    c.region('farm', 32, 32, 32, 20);  c.region('hand', 0, 52, 32, 12)
    c.region('thigh', 64, 54, 64, 26); c.region('shin', 64, 80, 64, 26)
    c.region('foot', 0, 64, 32, 16);   c.region('nose', 32, 52, 8, 8)
    c.region('g1', 0, 80, 32, 24);     c.region('g2', 32, 60, 32, 20)
    c.region('g3', 32, 80, 32, 24);    c.region('g4', 64, 106, 64, 22)
    c.region('g5', 0, 104, 32, 24);    c.region('g6', 32, 104, 32, 24)
    c.region('g7', 40, 52, 24, 8)

def skeleton(S):
    """S: proportions. joints follow the profile below."""
    h = S.get('h', 1.0); sw = S.get('sw', 1.0); lw = S.get('lw', 1.0)
    part('pelvis', (0, 0, 0.95 * h))
    part('torso', (0, 0, 1.03 * h), 'pelvis')
    part('head', (0, 0, 1.52 * h), 'torso')
    for s, sx in (('R', -1), ('L', 1)):
        ax = sx * 0.2 * sw
        part('upperarm_' + s, (ax, 0, 1.44 * h), 'torso')
        part('forearm_' + s, (ax + sx * 0.01, 0, (1.44 - 0.27 * S.get('arm', 1)) * h), 'upperarm_' + s)
        part('hand_' + s, (ax + sx * 0.02, 0, (1.44 - 0.51 * S.get('arm', 1)) * h), 'forearm_' + s)
        lx = sx * 0.095 * lw
        part('thigh_' + s, (lx, 0, 0.92 * h), 'pelvis')
        part('shin_' + s, (lx, 0, 0.5 * h), 'thigh_' + s)
        part('foot_' + s, (lx, 0, 0.09 * h), 'shin_' + s)

def body(c, S):
    """lofted realistic body. S scales: h height, g girth, belly, sw shoulders, lw leg spacing, arm length"""
    h = S.get('h', 1.0); g = S.get('g', 1.0); sw = S.get('sw', 1.0); bel = S.get('belly', 1.0)
    hd = S.get('headsz', 1.0); arm = S.get('arm', 1.0); lw = S.get('lw', 1.0); limbg = S.get('limb', 1.0)
    Z = lambda z: z * h
    # head + nose
    H = [(1.80, .02, .025, 0, .005), (1.785, .066, .08, 0, .005), (1.745, .083, .1, 0, 0), (1.70, .086, .102, 0, -.005),
         (1.655, .08, .1, 0, -.01), (1.615, .066, .086, 0, -.013), (1.585, .036, .05, 0, -.036), (1.565, .045, .046, 0, .01), (1.50, .052, .05, 0, .012)]
    hz0 = 1.52
    loft('head', 'head', c, [(Z(hz0) + (z - hz0) * hd, rx * hd, ry * hd, x, y * hd) for z, rx, ry, x, y in H], sides=8, cap1=False)
    nz = lambda z: Z(hz0) + (z - hz0) * hd
    wedge('head', 'nose', c, [(0, -.103 * hd, nz(1.705)), (-.02 * hd, -.098 * hd, nz(1.655)), (0, -.122 * hd, nz(1.66))], [(.5, 0), (0, 1), (.5, .8)])
    wedge('head', 'nose', c, [(0, -.103 * hd, nz(1.705)), (0, -.122 * hd, nz(1.66)), (.02 * hd, -.098 * hd, nz(1.655))], [(.5, 0), (.5, .8), (1, 1)])
    wedge('head', 'nose', c, [(-.02 * hd, -.098 * hd, nz(1.655)), (.02 * hd, -.098 * hd, nz(1.655)), (0, -.122 * hd, nz(1.66))], [(0, 1), (1, 1), (.5, .8)])
    # torso
    T = [(1.52, .06, .055, 0, .01), (1.495, .12, .08, 0, .01), (1.465, .175, .1, 0, .005), (1.42, .19, .112, 0, 0), (1.33, .175, .12, 0, -.005),
         (1.20, .155, .105 * bel, 0, -.01 * (bel - 1) * 4), (1.08, .145, .098 * bel, 0, -.01 * (bel - 1) * 4), (1.00, .152, .1, 0, 0)]
    loft('torso', 'torso', c, [(Z(z), rx * g * (sw if z > 1.4 else 1), ry * g, x, y) for z, rx, ry, x, y in T], sides=8, cap1=False)
    loft('pelvis', 'pelvis', c, [(Z(1.03), .153 * g, .1 * g, 0, 0), (Z(.94), .168 * g, .11 * g, 0, .005), (Z(.86), .12 * g, .09 * g, 0, 0)], sides=8, cap0=False)
    for s, sx in (('R', -1), ('L', 1)):
        ax = sx * 0.2 * sw
        ua = 'upperarm_' + s
        L = limbg
        loft(ua, 'uarm', c, [(Z(1.47), .062 * L, .062 * L, ax - sx * .01, 0), (Z(1.4), .058 * L, .06 * L, ax, 0),
                             (Z(1.44 - .14 * arm), .048 * L, .05 * L, ax + sx * .005, .005), (Z(1.44 - .27 * arm), .04 * L, .042 * L, ax + sx * .01, 0)], sides=6)
        loft('forearm_' + s, 'farm', c, [(Z(1.44 - .25 * arm), .043 * L, .045 * L, ax + sx * .01, 0), (Z(1.44 - .33 * arm), .045 * L, .048 * L, ax + sx * .012, -.005),
                                         (Z(1.44 - .46 * arm), .034 * L, .03 * L, ax + sx * .018, 0), (Z(1.44 - .51 * arm), .03 * L, .026 * L, ax + sx * .02, 0)], sides=6)
        hz = Z(1.44 - .51 * arm)
        hx = ax + sx * .02
        loft('hand_' + s, 'hand', c, [(hz + .01, .022 * L, .03 * L, hx, 0), (hz - .06, .025 * L, .046 * L, hx, -.005),
                                      (hz - .13, .019 * L, .04 * L, hx, -.008), (hz - .16, .01 * L, .02 * L, hx, -.01)], sides=6)
        lx = sx * 0.095 * lw
        gt = 1 + (g - 1) * 0.45
        loft('thigh_' + s, 'thigh', c, [(Z(.98), .09 * gt * L, .095 * gt * L, lx, 0), (Z(.85), .085 * gt * L, .09 * gt * L, lx, -.005),
                                        (Z(.65), .066 * L, .07 * L, lx, 0), (Z(.49), .055 * L, .058 * L, lx, -.005)], sides=8)
        loft('shin_' + s, 'shin', c, [(Z(.52), .056 * L, .06 * L, lx, -.005), (Z(.38), .055 * L, .062 * L, lx, .012),
                                      (Z(.2), .04 * L, .045 * L, lx, 0), (Z(.09), .037 * L, .04 * L, lx, 0)], sides=8)
        loft('foot_' + s, 'foot', c, [(.065, .04, .05, lx, Z(.07)), (.03, .048, .06, lx, Z(.065)), (-.06, .05, .045, lx, .05),
                                      (-.15, .046, .034, lx, .035), (-.19, .03, .02, lx, .025)], sides=6, axis='y', flat=0.45)

# ------------------------------------------------------------------ painters
def paint_face(c, skin, eye=0x1a1612, white=0xd8d0c0, lip=None, brow=0x2a2018, hair=None, hairline=0.3,
               sunken=False, teeth=False, gore=False, beard=None):
    c.fill('head', skin, noise=0.05)
    c.fill('nose', skin, noise=0.05)
    c.shade('nose', 1.05, 0.85, 1.0)
    dark = hexf(skin) * 0.7
    # ears at the sides (u = .25 and .75), jaw shadow under the chin
    for u in (.24, .76): c.rect('head', u - .03, u + .03, .33, .55, hexf(skin) * 0.85)
    c.rect('head', 0, 1, .78, 1, hexf(skin) * 0.8)
    if sunken:
        c.sym('head', .02, .1, .30, .45, hexf(skin) * 0.55)
    c.sym('head', .025, .085, .35, .42, white)
    c.sym('head', .04, .07, .35, .42, eye)
    c.sym('head', .02, .1, .3, .34, brow)
    c.rect('head', .47, .53, .4, .58, dark)                      # nose shadow
    c.rect('head', .42, .58, .63, .67, lip if lip is not None else hexf(skin) * 0.6)
    if teeth:
        c.rect('head', .43, .57, .62, .7, 0x1a0808); c.rect('head', .44, .56, .62, .64, 0xc8c0a0)
    if beard is not None:
        c.rect('head', .36, .64, .56, .8, beard, a=0.5)
    if hair is not None:
        c.rect('head', 0, 1, 0, hairline, hair, noise=0.12)
        c.rect('head', 0, .3, 0, .62, hair, noise=0.12); c.rect('head', .7, 1, 0, .62, hair, noise=0.12)   # back of the head
        for u in np.linspace(.32, .68, 8):
            c.rect('head', u, u + .03, hairline, hairline + rng.random() * .05, hair)
    if gore:
        c.dirt('head', 0x5a1010, .06, 2, .7)
    c.shade('head', 1.08, 0.8, 0.85)

def shirt_details(c, r, buttons=True, collar=0xffffff):
    c.vline(r, .5, hexf(collar) * 0.75, 0.1, 1)
    if buttons:
        for v in np.linspace(.2, .9, 5): c.px(r, .505, v, 0xe8e8e0)

# ---------------------------------------------------------------- THE CARRIER
def carrier():
    c = Canvas(); layout(c); reset()
    S = {'sw': 1.05, 'g': 1.04}
    skeleton(S); body(c, S)
    OD, OD2, OD3 = 0x5d6447, 0x3f4532, 0x7a7d5c
    # balaclava + gas mask on the face
    paint_face(c, 0x2a2a2c, hair=None)
    c.fill('head', 0x26272a, noise=0.08)
    c.rect('head', .3, .7, .3, .85, 0x18191b)                      # mask body
    for du in (-.11, .11):
        u = .5 + du
        c.rect('head', u - .065, u + .065, .32, .5, 0x3a3c3e)
        c.rect('head', u - .045, u + .045, .35, .47, 0x20b8ff)
        c.rect('head', u - .02, u + .025, .36, .4, 0xc8f4ff)
    c.rect('head', .44, .56, .55, .8, 0x2e3032)
    c.fill('nose', 0x18191b)
    c.shade('head', 1.0, .8, .8)
    # helmet: a dome over the head
    hd = 1.0; z0 = 1.52
    loft('head', 'g1', c, [(1.845, .03, .035, 0, .005), (1.83, .09, .1, 0, .005), (1.79, .118, .13, 0, .0), (1.735, .124, .136, 0, .0),
                           (1.715, .126, .138, 0, .004)], sides=8, cap1=False)
    c.camo('g1', OD, OD2, OD3, 5); c.hline('g1', .95, 0x2a2e22, 0, 1, 2); c.rect('g1', .44, .56, .5, .9, 0x2a2c2e)   # NVG mount
    c.shade('g1', 1.1, .8, .85)
    # filter canister
    loft('head', 'g7', c, [(-.12, .028, .028, 0, 1.6), (-.16, .032, .032, 0, 1.58), (-.175, .032, .032, 0, 1.575)], sides=6, axis='y')
    c.fill('g7', 0x4a4c4e); c.hline('g7', .5, 0x2a2a2a); c.rect('g7', 0, 1, .8, 1, 0x1a1a1a)
    # shirt / sleeves / trousers in woodland camo
    for r in ('torso', 'uarm', 'farm', 'thigh', 'shin', 'pelvis'):
        c.camo(r, OD, OD2, OD3, 5)
    c.rect('farm', 0, 1, 0, .22, OD3); c.hline('farm', .22, OD2)       # rolled cuff
    c.rect('farm', 0, 1, .85, 1, 0x1e1e1c)                              # glove cuff
    c.fill('hand', 0x1e1e1c, noise=0.1); c.rect('hand', 0, 1, .55, .6, 0x2c2c2a)
    c.rect('uarm', .6, .9, .25, .55, 0x4a503a); c.rect('uarm', .66, .84, .3, .5, 0x6a7a5a)   # sleeve patch
    # plate carrier over the torso
    loft('torso', 'g4', c, [(1.47, .19, .115, 0, .0), (1.43, .222, .14, 0, -.005), (1.30, .212, .148, 0, -.014), (1.16, .19, .138, 0, -.012), (1.11, .184, .13, 0, -.006)],
         sides=8, cap0=False, cap1=False, flat=0.35)
    c.fill('g4', 0x8a7656, noise=0.06)
    for v in np.linspace(.15, .9, 7): c.hline('g4', v, 0x5a4a34)        # MOLLE webbing
    for du in (-.11, 0, .11):
        c.rect('g4', .5 + du - .045, .5 + du + .045, .52, .95, 0x9a8662); c.rect('g4', .5 + du - .045, .5 + du + .045, .52, .58, 0x6a5a40)
    c.rect('g4', .4, .6, .2, .42, 0x7a6a4c); c.rect('g4', .46, .52, .26, .34, 0xc84030)   # admin pouch + patch
    c.rect('g4', .72, .86, .3, .8, 0x2a2c2e)                            # radio
    c.shade('g4', 1.08, .82, .85)
    c.shade('torso', 1.05, .85, .85)
    # backpack
    quadbox('torso', 'g3', c, (0, .21, 1.3), (.15, .07, .17))
    c.fill('g3', 0x7a6a48, noise=0.08); c.rect('g3', .1, .9, .55, .9, 0x6a5a3c); c.hline('g3', .5, 0x4a3e28); c.hline('g3', .12, 0x4a3e28)
    c.shade('g3', 1.05, .8, 1.0)
    # pelvis: belt + pouches
    c.rect('pelvis', 0, 1, 0, .4, 0x2a2c24); c.rect('pelvis', .47, .53, .05, .35, 0x7a7a72)
    for u in (.2, .3, .7, .8): c.rect('pelvis', u - .04, u + .04, .1, .6, 0x4a5038)
    c.shade('pelvis', 1, .8, .85)
    # thigh: cargo pocket + holster on the right leg; shin: knee pad; boots
    c.rect('thigh', .18, .32, .35, .7, 0x4a503a); c.hline('thigh', .35, 0x30362a, .18, .32)
    c.rect('thigh', .68, .82, .35, .7, 0x4a503a); c.hline('thigh', .35, 0x30362a, .68, .82)
    c.shade('thigh', 1.0, .85, .85)
    c.rect('shin', .32, .68, 0, .28, 0x222220); c.rect('shin', .38, .62, .04, .22, 0x323230)
    c.rect('shin', 0, 1, .78, 1, 0x3a2c20)                              # boot tops
    c.shade('shin', 1.0, .85, .85)
    c.fill('foot', 0x3a2c20, noise=0.08); c.rect('foot', 0, 1, .82, 1, 0x141414)
    for v in (.2, .35, .5): c.hline('foot', v, 0x1a120c, .4, .6)
    c.shade('foot', 1.0, .85, .9)
    return finish('ps1_carrier', c)

# ---------------------------------------------------------------- INFECTED
def zombie_limbs(c, skin, sleeve, pants, shoe, sleeve_len=0.5, blood=True):
    c.fill('uarm', sleeve, noise=0.06)
    if sleeve_len < 1: c.rect('uarm', 0, 1, sleeve_len, 1, skin, noise=0.06)
    c.fill('farm', skin, noise=0.06)
    c.fill('hand', skin, noise=0.06); c.rect('hand', 0, 1, .8, 1, hexf(skin) * 0.7)
    c.fill('thigh', pants, noise=0.07); c.fill('shin', pants, noise=0.07); c.fill('pelvis', pants, noise=0.07)
    c.fill('foot', shoe, noise=0.08); c.rect('foot', 0, 1, .82, 1, hexf(shoe) * 0.5)
    if blood:
        for r in ('farm', 'hand', 'shin', 'thigh'): c.dirt(r, 0x4a0c0c, .05, 2, .6)
        c.dirt('shin', 0x2a2218, .12, 2, .5)
    for r in ('uarm', 'farm', 'hand', 'thigh', 'shin', 'pelvis', 'foot'): c.shade(r, 1.0, .82, .85)

def shambler_a():
    c = Canvas(); layout(c); reset()
    S = {'g': 0.98, 'belly': 1.08}; skeleton(S); body(c, S)
    SKIN = 0x8a9478
    paint_face(c, SKIN, eye=0xd8d070, white=0x6a6a40, hair=0x2a2018, hairline=.27, sunken=True, teeth=True, gore=True)
    c.fill('torso', 0xd8d4c8, noise=0.05)
    shirt_details(c, 'torso', collar=0xd8d4c8)
    c.rect('torso', .47, .53, .05, .8, 0x8a2a2a); c.rect('torso', .46, .54, .05, .12, 0x6a1a1a)    # tie
    for v in np.linspace(.15, .75, 6): c.hline('torso', v, 0x5a1414, .47, .53)
    c.rect('torso', .56, .72, .35, .7, 0x5a1010, noise=0.15); c.rect('torso', .6, .68, .42, .6, 0x6a7058)   # bite wound
    c.dirt('torso', 0x6a2a1a, .05, 2, .5); c.dirt('torso', 0x8a8470, .08, 3, .4)
    c.shade('torso', 1.05, .8, .85)
    zombie_limbs(c, SKIN, 0xd8d4c8, 0x30343c, 0x1a1410, sleeve_len=1.0)
    c.rect('farm', 0, 1, 0, .4, 0xc8c4b8)                              # rolled shirt sleeves
    c.rect('pelvis', 0, 1, 0, .35, 0x1a1a1a); c.rect('pelvis', .47, .53, .05, .3, 0x9a9a90)
    return finish('ps1_shambler_a', c)

def shambler_b():
    c = Canvas(); layout(c); reset()
    S = {'g': 0.95, 'h': 0.97}; skeleton(S); body(c, S)
    SKIN = 0x9aa088
    paint_face(c, SKIN, eye=0xd8d070, white=0x6a6a40, hair=0x6a4a2a, hairline=.32, sunken=True, teeth=False, gore=True)
    c.rect('head', .44, .56, .62, .74, 0x1a0808)
    HOOD = 0x8a2a2a
    c.fill('torso', HOOD, noise=0.06)
    c.rect('torso', .38, .62, .62, .88, hexf(HOOD) * 0.8); c.hline('torso', .62, hexf(HOOD) * 0.6, .38, .62)   # kangaroo pocket
    c.rect('torso', .44, .56, .25, .45, 0xe0c040); c.rect('torso', .47, .53, .3, .4, 0x8a2a2a)              # logo
    c.vline('torso', .47, 0xd8d0c0, 0, .3); c.vline('torso', .53, 0xd8d0c0, 0, .3)                         # strings
    c.rect('torso', 0, 1, 0, .1, hexf(HOOD) * 0.7)
    c.dirt('torso', 0x4a0c0c, .06, 2, .6)
    c.shade('torso', 1.05, .8, .85)
    quadbox('torso', 'g3', c, (0, .085, 1.49), (.1, .045, .035))                      # hood bunched at the neck
    c.fill('g3', hexf(HOOD) * 0.85); c.shade('g3', 1, .7, 1)
    zombie_limbs(c, SKIN, HOOD, 0x3a4a6a, 0xd8d8d0, sleeve_len=1.0)
    c.rect('farm', 0, 1, 0, .55, HOOD); c.rect('farm', 0, 1, .5, .56, hexf(HOOD) * 0.7)
    c.dirt('thigh', 0x2a3448, .1, 2, .5); c.rect('thigh', .2, .3, .5, .58, 0x6a8ab0)    # worn knee
    c.rect('foot', 0, 1, .7, .82, 0xb02020)
    return finish('ps1_shambler_b', c)

def leaper():
    c = Canvas(); layout(c); reset()
    S = {'g': 0.9, 'arm': 1.35, 'limb': 0.9}; skeleton(S); body(c, S)
    SKIN = 0x8a9488
    paint_face(c, SKIN, eye=0xff4020, white=0x400808, sunken=True, teeth=True, gore=True)
    HOOD = 0x2a3a4a
    # hood up: a cowl over the head
    loft('head', 'g1', c, [(1.83, .02, .02, 0, .02), (1.8, .1, .11, 0, .02), (1.72, .115, .125, 0, .01), (1.62, .11, .12, 0, .03), (1.54, .1, .1, 0, .04)], sides=8, cap1=False)
    c.fill('g1', HOOD, noise=0.07); c.rect('g1', .36, .64, .4, 1, 0x0c0c10); c.shade('g1', 1.05, .8, .8)
    c.fill('torso', HOOD, noise=0.07); c.vline('torso', .5, 0x8a8a8a, .1, 1)
    c.rect('torso', 0, 1, .9, 1, hexf(HOOD) * 0.7); c.dirt('torso', 0x4a0c0c, .07, 2, .6); c.shade('torso', 1.05, .8, .85)
    zombie_limbs(c, SKIN, HOOD, 0x2c2c30, 0x2a2a2a, sleeve_len=1.0)
    c.rect('farm', 0, 1, 0, .4, HOOD)
    c.fill('hand', 0xc8c0a8, noise=0.1)                                  # taped hands
    for v in (.2, .4, .6): c.hline('hand', v, 0x8a8470)
    c.rect('hand', 0, 1, .85, 1, 0x5a1010)
    for r in ('hand',): c.shade(r, 1, .8, .85)
    c.rect('thigh', .2, .3, 0, 1, 0xa8a8a8); c.rect('thigh', .7, .8, 0, 1, 0xa8a8a8)    # track stripes
    return finish('ps1_leaper', c)

def bloater():
    c = Canvas(); layout(c); reset()
    S = {'g': 1.55, 'belly': 1.9, 'sw': 1.25, 'lw': 1.3, 'limb': 1.2, 'headsz': 0.95}; skeleton(S); body(c, S)
    SKIN = 0xa0a868
    paint_face(c, SKIN, eye=0xe8e080, white=0x6a6a30, sunken=True, teeth=False, gore=False)
    c.rect('head', .42, .58, .6, .72, 0x2a1008)
    c.fill('torso', SKIN, noise=0.07)
    for _ in range(26):                                                   # pustules
        u, v = rng.random(), 0.2 + rng.random() * 0.75
        c.rect('torso', u - .03, u + .03, v - .04, v + .04, 0xd8d050); c.rect('torso', u - .012, u + .012, v - .015, v + .015, 0xf8f0a0)
    c.dirt('torso', 0x6a7038, .12, 2, .5)
    c.rect('torso', 0, 1, .86, 1, 0x3a3428)                              # tight vest hem
    c.shade('torso', 1.05, .78, .8)
    zombie_limbs(c, SKIN, SKIN, 0x3a3428, 0x2a2418, sleeve_len=0.0, blood=False)
    for r in ('farm', 'uarm'): c.dirt(r, 0xd8d050, .06, 2, .8)
    return finish('ps1_bloater', c)

def screamer():
    c = Canvas(); layout(c); reset()
    S = {'g': 0.88, 'h': 0.96, 'limb': 0.85, 'headsz': 1.02}; skeleton(S); body(c, S)
    SKIN = 0xb4aca8
    paint_face(c, SKIN, eye=0xff5040, white=0x5a1010, hair=0x9a9a98, hairline=.2, sunken=True, teeth=False)
    c.rect('head', .4, .6, .56, .9, 0x1a0606); c.rect('head', .43, .57, .58, .62, 0xc8c0a0)    # unhinged jaw
    c.rect('head', 0, .35, .2, 1, 0x8a8a88, noise=0.2); c.rect('head', .65, 1, .2, 1, 0x8a8a88, noise=0.2)   # long stringy hair
    c.shade('head', 1.05, .85, .85)
    DRESS = 0x4a3a4a
    c.fill('torso', DRESS, noise=0.06)
    for v in (.3, .45, .6): c.hline('torso', v, 0x7a6a7a, .3, .7)
    c.rect('torso', .42, .58, 0, .12, 0xd8d0c8)                           # lace collar
    c.dirt('torso', 0x2a1a2a, .08, 2, .5); c.shade('torso', 1.05, .8, .85)
    # long skirt hung from the pelvis (the legs swing underneath)
    loft('pelvis', 'g4', c, [(1.0, .16, .11, 0, 0), (.7, .22, .17, 0, .01), (.3, .27, .21, 0, .02)], sides=8, cap0=False, cap1=False)
    c.fill('g4', DRESS, noise=0.06)
    for u in np.linspace(0, 1, 9): c.vline('g4', u, hexf(DRESS) * 0.7)
    c.rect('g4', 0, 1, .9, 1, 0x2a1a2a); c.dirt('g4', 0x3a0a0a, .05, 2, .5); c.shade('g4', 1.05, .7, .85)
    zombie_limbs(c, SKIN, DRESS, 0xb4aca8, 0x1a1418, sleeve_len=1.0)
    c.fill('thigh', SKIN); c.fill('shin', SKIN); c.shade('shin', 1, .8, .85)
    return finish('ps1_screamer', c)

def juggernaut():
    c = Canvas(); layout(c); reset()
    S = {'h': 1.2, 'g': 1.65, 'sw': 1.6, 'lw': 1.35, 'limb': 1.55, 'arm': 1.05, 'headsz': 1.2, 'belly': 1.15}; skeleton(S); body(c, S)
    SKIN = 0x7a6a5a
    paint_face(c, SKIN, eye=0xffa040, white=0x6a2a08, sunken=True, teeth=True, gore=True)
    c.rect('head', 0, 1, 0, .3, 0x9a8e7a, noise=0.15); c.shade('head', 1.05, .85, .85)
    c.fill('torso', SKIN, noise=0.08)
    for (u0, u1, v0, v1) in ((.34, .48, .2, .45), (.52, .66, .2, .45), (.38, .62, .5, .7), (.0, .2, .15, .5), (.8, 1.0, .15, .5)):
        c.rect('torso', u0, u1, v0, v1, 0x9a8e7a, noise=0.12); c.hline('torso', v1, 0x4a4038, u0, u1)   # bone plates
    for _ in range(6):
        u = rng.random(); c.vline('torso', u, 0x8a3030, .3, .9)                        # veins
    c.shade('torso', 1.05, .78, .8)
    zombie_limbs(c, SKIN, SKIN, 0x2e2a24, SKIN, sleeve_len=0.0)
    c.rect('farm', 0, 1, .3, .9, 0x9a8e7a, noise=0.15)
    c.rect('hand', 0, 1, 0, 1, hexf(SKIN) * 0.9)
    return finish('ps1_juggernaut', c)

if __name__ == '__main__':
    want = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else None
    for n, f in (('carrier', carrier), ('shambler_a', shambler_a), ('shambler_b', shambler_b), ('leaper', leaper),
                 ('bloater', bloater), ('screamer', screamer), ('juggernaut', juggernaut)):
        if want and n not in want: continue
        f()
