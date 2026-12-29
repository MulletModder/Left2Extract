#!/usr/bin/env python3
"""Tiny headless libretro frontend for the Azahar (3DS) core: run a .3dsx, press buttons, save screenshots.
usage: retro.py core.so game.3dsx script.txt outdir
script lines:
  run N [A B X Y L R START SELECT UP DOWN LEFT RIGHT] [stick:x,y] [touch:x,y]   (x,y stick in -1..1, touch in bottom-screen px)
  shot NAME
"""
import ctypes as C, sys, os, time
import numpy as np
from PIL import Image

core_path, game, script, outdir = sys.argv[1:5]
os.makedirs(outdir, exist_ok=True)
lib = C.CDLL(core_path)

ENV = C.CFUNCTYPE(C.c_bool, C.c_uint, C.c_void_p)
VID = C.CFUNCTYPE(None, C.c_void_p, C.c_uint, C.c_uint, C.c_size_t)
AUD = C.CFUNCTYPE(None, C.c_int16, C.c_int16)
AUDB = C.CFUNCTYPE(C.c_size_t, C.c_void_p, C.c_size_t)
POLL = C.CFUNCTYPE(None)
INPUT = C.CFUNCTYPE(C.c_int16, C.c_uint, C.c_uint, C.c_uint, C.c_uint)

class retro_variable(C.Structure): _fields_ = [('key', C.c_char_p), ('value', C.c_char_p)]
class retro_game_info(C.Structure): _fields_ = [('path', C.c_char_p), ('data', C.c_void_p), ('size', C.c_size_t), ('meta', C.c_char_p)]
class retro_log_callback(C.Structure): _fields_ = [('log', C.c_void_p)]
class retro_framebuffer(C.Structure):
    _fields_ = [('data', C.c_void_p), ('width', C.c_uint), ('height', C.c_uint), ('pitch', C.c_size_t), ('format', C.c_int), ('access_flags', C.c_uint), ('memory_flags', C.c_uint)]

SYSDIR = C.c_char_p(os.path.abspath('/tmp/retro_sys').encode()); os.makedirs('/tmp/retro_sys', exist_ok=True)
OPTS = {b'citra_graphics_api': b'Software', b'citra_use_cpu_jit': b'enabled', b'citra_is_new_3ds': b'Old 3DS'}
keep = []
LOGF = C.CFUNCTYPE(None, C.c_int, C.c_char_p)
def _log(level, fmt):
    try:
        s = fmt.decode(errors='replace').strip()
        if level >= 2: print('[core]', s[:200])
    except Exception: pass
logcb = LOGF(_log); keep.append(logcb)

def env(cmd, data):
    cmd &= 0xFFFF
    if cmd == 10:   # SET_PIXEL_FORMAT
        return C.cast(data, C.POINTER(C.c_int))[0] == 1   # XRGB8888
    if cmd == 9 or cmd == 31:  # SYSTEM / SAVE dir
        C.cast(data, C.POINTER(C.c_char_p))[0] = SYSDIR.value; return True
    if cmd == 15:   # GET_VARIABLE
        v = C.cast(data, C.POINTER(retro_variable))[0]
        if v.key in OPTS:
            C.cast(data, C.POINTER(retro_variable))[0].value = C.c_char_p(OPTS[v.key]).value
            keep.append(OPTS[v.key]); return True
        return False
    if cmd == 27:   # GET_LOG_INTERFACE
        C.cast(data, C.POINTER(retro_log_callback))[0].log = C.cast(logcb, C.c_void_p); return True
    if cmd == 3:    # GET_CAN_DUPE
        C.cast(data, C.POINTER(C.c_bool))[0] = True; return True
    if cmd == 17:   # GET_VARIABLE_UPDATE
        C.cast(data, C.POINTER(C.c_bool))[0] = False; return True
    if cmd == 52:   # GET_CORE_OPTIONS_VERSION -> 0 = old style variables
        C.cast(data, C.POINTER(C.c_uint))[0] = 0; return True
    if cmd == 40:   # GET_CURRENT_SOFTWARE_FRAMEBUFFER
        return False
    if cmd == 56:   # GET_PREFERRED_HW_RENDER
        C.cast(data, C.POINTER(C.c_int))[0] = 0; return True
    if cmd == 14:   # SET_HW_RENDER
        return False
    if cmd == 74:   # GET_JIT_CAPABLE
        C.cast(data, C.POINTER(C.c_bool))[0] = True; return True
    return False

frame = {'img': None}
def vid(data, w, h, pitch):
    if not data: return
    buf = (C.c_uint8 * (pitch * h)).from_address(data)
    a = np.frombuffer(buf, np.uint8).reshape(h, pitch)[:, :w * 4].reshape(h, w, 4)
    frame['img'] = a[:, :, [2, 1, 0]].copy()

state = {'btn': set(), 'stick': (0, 0), 'cstick': (0, 0), 'touch': None}
IDS = {'B': 0, 'Y': 1, 'SELECT': 2, 'START': 3, 'UP': 4, 'DOWN': 5, 'LEFT': 6, 'RIGHT': 7, 'A': 8, 'X': 9, 'L': 10, 'R': 11, 'ZL': 12, 'ZR': 13}
def inp(port, device, index, id_):
    if port != 0: return 0
    if device == 1:   # JOYPAD
        if id_ == 256:  # mask
            m = 0
            for b in state['btn']: m |= 1 << IDS[b]
            return m
        for b in state['btn']:
            if IDS[b] == id_: return 1
        return 0
    if device == 5 and index == 0:   # ANALOG left
        x, y = state['stick']
        return int(x * 32767) if id_ == 0 else int(-y * 32767)
    if device == 5 and index == 1:   # ANALOG right -> C-stick
        x, y = state['cstick']
        return int(x * 32767) if id_ == 0 else int(-y * 32767)
    if device == 6:   # POINTER
        t = state['touch']
        if t is None: return 0
        # pointer coords cover the whole 400x480 output; bottom screen sits at x 40..360, y 240..480
        px = (40 + t[0]) / 400 * 2 - 1; py = (240 + t[1]) / 480 * 2 - 1
        if id_ == 0: return int(px * 0x7fff)
        if id_ == 1: return int(py * 0x7fff)
        if id_ == 2: return 1
    if device == 2:   # MOUSE
        return 0
    return 0

cbs = [ENV(env), VID(vid), AUD(lambda l, r: None), AUDB(lambda d, n: n), POLL(lambda: None), INPUT(inp)]
keep += cbs
lib.retro_set_environment(cbs[0]); lib.retro_set_video_refresh(cbs[1]); lib.retro_set_audio_sample(cbs[2])
lib.retro_set_audio_sample_batch(cbs[3]); lib.retro_set_input_poll(cbs[4]); lib.retro_set_input_state(cbs[5])
lib.retro_init()
gi = retro_game_info(os.path.abspath(game).encode(), None, 0, None)
ok = lib.retro_load_game(C.byref(gi))
print('load_game', ok)
if not ok: sys.exit(1)
t0 = time.time(); nfr = 0
for line in open(script):
    p = line.split()
    if not p or p[0].startswith('#'): continue
    if p[0] == 'run':
        n = int(p[1]); state['btn'] = set(); state['stick'] = (0, 0); state['cstick'] = (0, 0); state['touch'] = None
        for q in p[2:]:
            if q.startswith('stick:'): x, y = q[6:].split(','); state['stick'] = (float(x), float(y))
            elif q.startswith('cstick:'): x, y = q[7:].split(','); state['cstick'] = (float(x), float(y))
            elif q.startswith('touch:'): x, y = q[6:].split(','); state['touch'] = (float(x), float(y))
            else: state['btn'].add(q)
        for _ in range(n): lib.retro_run(); nfr += 1
    elif p[0] == 'shot':
        if frame['img'] is not None:
            Image.fromarray(frame['img']).save(f'{outdir}/{p[1]}.png')
            print('shot', p[1], frame['img'].shape, f'{nfr} frames, {time.time() - t0:.1f}s')
        else:
            print('no frame yet for', p[1])
