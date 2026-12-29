// Left2Extract native: the 3DS Maker-style API the game scripts call, implemented on citro3d.
#include "engine.h"
#include "world.h"
#include "audio.h"
#include "actors.h"
#include "net.h"
#include "lua/lua.h"
#include "lua/lauxlib.h"
#include "lua/lualib.h"
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <string.h>
#include <math.h>
// 3DS Maker floored any number passed where it wanted an integer; do the same instead of raising
// "number has no integer representation" (e.g. a pulsing alpha of 37.9)
#undef luaL_checkinteger
#undef luaL_optinteger
#define luaL_checkinteger(l, n) ((lua_Integer)floor(luaL_checknumber(l, n)))
#define luaL_optinteger(l, n, d) ((lua_Integer)floor(luaL_optnumber(l, n, (lua_Number)(d))))
static inline lua_Integer c255(lua_Integer v) { return v < 0 ? 0 : v > 255 ? 255 : v; }

#define D2R 0.017453293f
#define L2E_VERSION "3.8.1"
static lua_State *L;
static u32 kdown, kheld; static touchPosition touch; static circlePosition circ_, cstk_;
static int scr_w = 400;
u32 clear_top = 0x1A2230FF, clear_bot = 0x12161CFF;
static bool on_top = true;

// ---------------------------------------------------------------- helpers
static u32 col_arg(lua_State *l, int i) {
    lua_Integer c = luaL_optinteger(l, i, 0xFFFFFF);
    if (c >= 0x100000000LL) {
        u32 a = (c >> 24) & 0xFF, rgb = c & 0xFFFFFF;
        return (rgb << 8) | a;
    }
    return ((u32)(c & 0xFFFFFF) << 8) | 0xFF;
}
static u32 col_rgb24(lua_State *l, int i) { lua_Integer c = luaL_optinteger(l, i, 0); return (u32)(c & 0xFFFFFF); }
static float F(lua_State *l, int i) { return (float)luaL_checknumber(l, i); }
static float FO(lua_State *l, int i, float d) { return (float)luaL_optnumber(l, i, d); }
static void ensure2d(void) { if (eng_mode3d) d2_begin(scr_w, 240); }
static const char *text_arg(lua_State *l, int i, char *buf, size_t n) {
    if (lua_type(l, i) == LUA_TNUMBER) {
        double v = lua_tonumber(l, i);
        if (v == floor(v) && fabs(v) < 1e15) snprintf(buf, n, "%lld", (long long)v); else snprintf(buf, n, "%.4g", v);
        return buf;
    }
    const char *s = luaL_tolstring(l, i, NULL); lua_pop(l, 1); return s;
}

// models by name (romfs:/mdl/<name>.l2m)
typedef struct { char name[32]; Model *m; } MCache;
static MCache mcache[96]; static int nmc;
Model *model_get(const char *name) {
    for (int i = 0; i < nmc; i++) if (!strcmp(mcache[i].name, name)) return mcache[i].m;
    char p[96]; snprintf(p, sizeof p, "romfs:/mdl/%s.l2m", name);
    Model *m = mdl_load(p);
    if (nmc < 96) { strncpy(mcache[nmc].name, name, 31); mcache[nmc++].m = m; }
    return m;
}

// sprites by name (romfs:/spr/<name>.l2t, RGBA8 padded to POT)
typedef struct { char name[32]; C3D_Tex *t; int w, h; } SCache;
static SCache scache[64]; static int nsc;
static SCache *sprite_get(const char *name) {
    for (int i = 0; i < nsc; i++) if (!strcmp(scache[i].name, name)) return &scache[i];
    if (nsc >= 64) return NULL;
    char base[40]; strncpy(base, name, 39); base[39] = 0; char *dot = strrchr(base, '.'); if (dot) *dot = 0;
    char p[96]; snprintf(p, sizeof p, "romfs:/spr/%s.l2t", base);
    SCache *s = &scache[nsc++]; memset(s, 0, sizeof *s); strncpy(s->name, name, 31);
    FILE *f = fopen(p, "rb");
    if (f) { u16 hd[8]; if (fread(hd, 2, 8, f) == 8) { s->w = hd[5]; s->h = hd[6]; } fclose(f); s->t = tex_load(p); }
    return s;
}

// ---------------------------------------------------------------- input
static int l_btn(lua_State *l) { lua_pushboolean(l, (kheld & (u32)luaL_checkinteger(l, 1)) != 0); return 1; }
static int l_btnp(lua_State *l) { lua_pushboolean(l, (kdown & (u32)luaL_checkinteger(l, 1)) != 0); return 1; }
static int l_stick_x(lua_State *l) { float v = circ_.dx / 150.f; if (fabsf(v) < 0.12f) v = 0; lua_pushnumber(l, v > 1 ? 1 : v < -1 ? -1 : v); return 1; }
static float cst_axis(int v, u32 neg, u32 pos) {
    float f = v / 140.f;
    if (fabsf(f) < 0.15f) f = 0;
    if (f == 0) { if (kheld & pos) f = 1; else if (kheld & neg) f = -1; }   // digital fallback (KEY_CSTICK_*)
    return f > 1 ? 1 : f < -1 ? -1 : f;
}
static int l_cstick_x(lua_State *l) { lua_pushnumber(l, cst_axis(cstk_.dx, KEY_CSTICK_LEFT, KEY_CSTICK_RIGHT)); return 1; }
static int l_cstick_y(lua_State *l) { lua_pushnumber(l, cst_axis(cstk_.dy, KEY_CSTICK_DOWN, KEY_CSTICK_UP)); return 1; }
static int l_stick_y(lua_State *l) { float v = circ_.dy / 150.f; if (fabsf(v) < 0.12f) v = 0; lua_pushnumber(l, v > 1 ? 1 : v < -1 ? -1 : v); return 1; }
static int l_touch_tap(lua_State *l) {
    float x = F(l, 1), y = F(l, 2), w = F(l, 3), h = F(l, 4);
    bool hit = (kdown & KEY_TOUCH) && touch.px >= x && touch.px < x + w && touch.py >= y && touch.py < y + h;
    lua_pushboolean(l, hit); return 1;
}

// ---------------------------------------------------------------- 3D
static float cam_e[3], cam_t[3];
static int l_camera(lua_State *l) {
    cam_e[0] = F(l, 1); cam_e[1] = F(l, 2); cam_e[2] = F(l, 3); cam_t[0] = F(l, 4); cam_t[1] = F(l, 5); cam_t[2] = F(l, 6);
    float fov = FO(l, 8, 50);
    eng_bind3d();
    // the in-game camera hangs about 12 m from what it looks at: a further near plane there gives the
    // depth buffer five times the resolution. Close-up cameras (title, barracks) keep the short one.
    float dx = cam_e[0] - cam_t[0], dy = cam_e[1] - cam_t[1], dz = cam_e[2] - cam_t[2];
    float zn = dy > 5 && dx * dx + dy * dy + dz * dz > 64 ? 1.5f : 0.3f;
    eng_camera((V3){cam_e[0], cam_e[1], cam_e[2]}, (V3){cam_t[0], cam_t[1], cam_t[2]}, fov, zn, 70.f);
    return 0;
}
static int l_fog(lua_State *l) { eng_fog(col_rgb24(l, 1), F(l, 2), F(l, 3)); return 0; }
static int l_fog_off(lua_State *l) { eng_fog_off(); return 0; }
// light(amb, diff, dx, dy, dz [, ambient rgb tint 0xRRGGBB, sun rgb tint 0xRRGGBB])
static int l_light(lua_State *l) {
    float a = F(l, 1), d = F(l, 2);
    u32 at = (u32)luaL_optinteger(l, 6, 0xFFFFFF), dt = (u32)luaL_optinteger(l, 7, 0xFFFFFF);
    float A[3] = {a * ((at >> 16) & 255) / 255.f, a * ((at >> 8) & 255) / 255.f, a * (at & 255) / 255.f};
    float D[3] = {d * ((dt >> 16) & 255) / 255.f, d * ((dt >> 8) & 255) / 255.f, d * (dt & 255) / 255.f};
    eng_light_rgb((V3){FO(l, 3, -0.4f), FO(l, 4, -1), FO(l, 5, -0.5f)}, A, D);
    return 0;
}
// flash(x, y, z, strength): dynamic warm point light (muzzle flash, explosions); strength 0 turns it off
static int l_flash(lua_State *l) {
    float k = FO(l, 4, 1);
    if (k <= 0) eng_flash_off();
    else eng_flash((V3){F(l, 1), F(l, 2), F(l, 3)}, 1.2f * k, 0.85f * k, 0.45f * k, FO(l, 5, 6));
    return 0;
}

static const char *map_alias(const char *n) {
    if (!strncmp(n, "town", 4)) return "town";
    if (!strncmp(n, "mall", 4) || !strncmp(n, "m6", 2)) return "maul";
    return n;
}
static char cur_map[32] = "town";
static int l_map_load(lua_State *l) {
    const char *n = map_alias(luaL_checkstring(l, 1));
    strncpy(cur_map, n, 31); world_load(n);
    return 0;
}
static int l_map_draw(lua_State *l) {
    int maxlayer = (int)luaL_optinteger(l, 1, 99);
    float r = FO(l, 2, 34);
    world_draw(cur_map, maxlayer, cam_t[0], cam_t[2], r);
    return 0;
}
static int l_map_glass(lua_State *l) {
    world_draw_glass(cur_map, (int)luaL_optinteger(l, 1, 99), cam_t[0], cam_t[2], FO(l, 2, 34), lua_toboolean(l, 3));
    return 0;
}
static int l_map_collide(lua_State *l) {
    CollideResult r = world_collide(F(l, 1), F(l, 2), F(l, 3), F(l, 4), F(l, 5), F(l, 6), FO(l, 7, 0.3f), FO(l, 8, 1.6f));
    lua_pushnumber(l, r.x); lua_pushnumber(l, r.y); lua_pushnumber(l, r.z);
    lua_pushboolean(l, r.ground); lua_pushboolean(l, r.wall); lua_pushboolean(l, r.ceil);
    return 6;
}
static int l_map_raycast(lua_State *l) {
    float hx, hy, hz, hd;
    bool hit = world_raycast(F(l, 1), F(l, 2), F(l, 3), F(l, 4), F(l, 5), F(l, 6), F(l, 7), &hx, &hy, &hz, &hd);
    lua_pushboolean(l, hit);
    if (!hit) { hx = hy = hz = 0; hd = F(l, 7); }
    lua_pushnumber(l, hx); lua_pushnumber(l, hy); lua_pushnumber(l, hz); lua_pushnumber(l, hd);
    return 5;
}

static const char *MODEL_MAP[][2] = {
    {"props_ammo", "ps1_item_ammo"}, {"props_medkit", "ps1_item_medkit"}, {"props_adren", "ps1_item_adren"},
    {"props_pipebomb", "ps1_item_pipebomb"}, {"props_bile", "ps1_item_bile"}, {"props_fireammo", "ps1_item_fireammo"},
    {"props_radio", "ps1_item_radio"}, {"props_relay", "ps1_item_relay"}, {"props_flare", "ps1_item_flare"},
    {"props_case", "ps1_item_case"}, {"props_alarm", "ps1_item_alarm"}, {"humvee", "ps1_veh_humvee"}, {"heli", "ps1_veh_heli"},
    {NULL, NULL}};
static int l_model_draw(lua_State *l) {
    char n[48]; strncpy(n, luaL_checkstring(l, 1), 47); n[47] = 0;
    char *dot = strrchr(n, '.'); if (dot) *dot = 0;
    float x = F(l, 2), y = F(l, 3), z = F(l, 4), rx = FO(l, 5, 0), ry = FO(l, 6, 0), rz = FO(l, 7, 0), sc = FO(l, 8, 1);
    if (!eng_mode3d) eng_bind3d();
    if (!strncmp(n, "gun_", 4)) { draw_weapon(atoi(n + 4), x, y, z, ry, rx, sc); return 0; }
    if (!strcmp(n, "barracks")) { world_draw("barracks", 99, x, z, 40); return 0; }
    if (!strncmp(n, "carrier_arms", 12)) return 0;             // arms are part of the posed character now
    if (!strncmp(n, "carrier_", 8)) { draw_char(CH_CARRIER, x, y, z, ry, rx, POSE_IDLE, 0, -1, 0, sc); return 0; }
    if (!strcmp(n, "heli_rotor")) {
        Model *m = model_get("ps1_veh_heli"); if (!m) return 0;
        int ri = mdl_part(m, "rotor"); if (ri < 0) return 0;
        C3D_Mtx root; Mtx_Identity(&root); Mtx_Translate(&root, x, y - 3.05f + 2.85f, z, true);
        Mtx_RotateY(&root, ry * D2R, true);
        PartPose pp[MAX_PARTS]; memset(pp, 0, sizeof pp);
        u32 skip = ~(1u << ri);
        mdl_draw_mtx(m, &root, pp, skip, NULL);
        return 0;
    }
    const char *mapped = n;
    for (int i = 0; MODEL_MAP[i][0]; i++) if (!strcmp(n, MODEL_MAP[i][0])) { mapped = MODEL_MAP[i][1]; break; }
    Model *m = model_get(mapped);
    if (!m) return 0;
    if (!strcmp(n, "heli")) {
        V3 c; float rad = mdl_radius(m, &c);
        if (!eng_visible((V3){x, y + 2, z}, rad + 1)) return 0;
        int ri = mdl_part(m, "rotor");
        C3D_Mtx root; Mtx_Identity(&root); Mtx_Translate(&root, x, y, z, true);
        Mtx_RotateY(&root, ry * D2R, true); Mtx_RotateX(&root, rx * D2R, true);
        mdl_draw_mtx(m, &root, NULL, ri >= 0 ? (1u << ri) : 0, NULL);
        return 0;
    }
    mdl_draw(m, (V3){x, y, z}, ry * D2R, rx * D2R, rz * D2R, sc, NULL);
    return 0;
}
// draw_char(kind, x, y, z, yaw, pitch, pose, phase, weapon, swing, scale)
static int l_draw_char(lua_State *l) {
    if (!eng_mode3d) eng_bind3d();
    int n = draw_char((int)luaL_checkinteger(l, 1), F(l, 2), F(l, 3), F(l, 4), FO(l, 5, 0), FO(l, 6, 0), (int)luaL_optinteger(l, 7, 0),
                      FO(l, 8, 0), (int)luaL_optinteger(l, 9, -1), FO(l, 10, 0), FO(l, 11, 1));
    lua_pushinteger(l, n); return 1;
}
// char_muzzle(weapon, x, y, z, yaw) -> world position of that gun's muzzle as draw_char holds it
static int l_char_muzzle(lua_State *l) {
    V3 m = char_muzzle((int)luaL_checkinteger(l, 1), F(l, 2), F(l, 3), F(l, 4), F(l, 5));
    lua_pushnumber(l, m.x); lua_pushnumber(l, m.y); lua_pushnumber(l, m.z); return 3;
}
static int l_last_muzzle(lua_State *l) { lua_pushnumber(l, last_muzzle.x); lua_pushnumber(l, last_muzzle.y); lua_pushnumber(l, last_muzzle.z); return 3; }

static int l_billboard(lua_State *l) {
    SCache *s = sprite_get(luaL_checkstring(l, 1)); if (!s || !s->t) return 0;
    float x = F(l, 2), y = F(l, 3), z = F(l, 4), w = FO(l, 5, 1) * 0.5f, h = FO(l, 6, 1) * 0.5f, rot = FO(l, 7, 0) * D2R;
    V3 r = eng_cam_right(), u = eng_cam_up();
    float c = cosf(rot), sn = sinf(rot);
    V3 ax = {r.x * c + u.x * sn, r.y * c + u.y * sn, r.z * c + u.z * sn}, ay = {-r.x * sn + u.x * c, -r.y * sn + u.y * c, -r.z * sn + u.z * c};
    V3 p[4] = {{x - ax.x * w + ay.x * h, y - ax.y * w + ay.y * h, z - ax.z * w + ay.z * h}, {x + ax.x * w + ay.x * h, y + ax.y * w + ay.y * h, z + ax.z * w + ay.z * h},
               {x + ax.x * w - ay.x * h, y + ax.y * w - ay.y * h, z + ax.z * w - ay.z * h}, {x - ax.x * w - ay.x * h, y - ax.y * w - ay.y * h, z - ax.z * w - ay.z * h}};
    float u1 = s->w / (float)s->t->width, v1 = 1 - s->h / (float)s->t->height;
    bool add_ = strstr(s->name, "glow") || strstr(s->name, "muzzle") || strstr(s->name, "fire");
    eng_quad3d(s->t, p, 0, 1, u1, v1, add_);
    return 0;
}
static int l_plane_tex(lua_State *l) {
    SCache *s = sprite_get(luaL_checkstring(l, 1)); if (!s || !s->t) return 0;
    float x = F(l, 2), y = F(l, 3), z = F(l, 4), w = FO(l, 5, 1) * 0.5f, h = FO(l, 6, 1) * 0.5f, rot = FO(l, 7, 0) * D2R;
    float c = cosf(rot), sn = sinf(rot);
    float ax = c * w, az = -sn * w, bx = sn * h, bz = c * h;
    V3 p[4] = {{x - ax - bx, y, z - az - bz}, {x + ax - bx, y, z + az - bz}, {x + ax + bx, y, z + az + bz}, {x - ax + bx, y, z - az + bz}};
    float u1 = s->w / (float)s->t->width, v1 = 1 - s->h / (float)s->t->height;
    bool add_ = strstr(s->name, "glow") != NULL || strstr(s->name, "swoosh") != NULL;
    eng_quad3d(s->t, p, 0, 1, u1, v1, add_);
    return 0;
}
static int l_world_to_screen(lua_State *l) {
    float sx = 0, sy = 0;
    bool v = eng_world_to_screen((V3){F(l, 1), F(l, 2), F(l, 3)}, &sx, &sy);
    lua_pushnumber(l, sx); lua_pushnumber(l, sy); lua_pushboolean(l, v);
    return 3;
}

// ---------------------------------------------------------------- 2D
static int l_cls(lua_State *l) {
    u32 c = col_arg(l, 1);
    if (on_top) clear_top = c; else clear_bot = c;
    ensure2d(); d2_rect(0, 0, scr_w, 240, c);
    return 0;
}
static int l_rgba(lua_State *l) {
    lua_Integer r = c255(luaL_checkinteger(l, 1)), g = c255(luaL_checkinteger(l, 2)), b = c255(luaL_checkinteger(l, 3)), a = c255(luaL_optinteger(l, 4, 255));
    lua_pushinteger(l, 0x100000000LL | (a << 24) | (r << 16) | (g << 8) | b); return 1;
}
static int l_rectfill(lua_State *l) { ensure2d(); d2_rect(F(l, 1), F(l, 2), F(l, 3), F(l, 4), col_arg(l, 5)); return 0; }
static int l_rect(lua_State *l) {
    ensure2d(); float x = F(l, 1), y = F(l, 2), w = F(l, 3), h = F(l, 4); u32 c = col_arg(l, 5);
    d2_rect(x, y, w, 1, c); d2_rect(x, y + h - 1, w, 1, c); d2_rect(x, y, 1, h, c); d2_rect(x + w - 1, y, 1, h, c); return 0;
}
static int l_line(lua_State *l) { ensure2d(); d2_line(F(l, 1), F(l, 2), F(l, 3), F(l, 4), col_arg(l, 5)); return 0; }
static int l_circ(lua_State *l) {
    ensure2d(); float x = F(l, 1), y = F(l, 2), r = F(l, 3); u32 c = col_arg(l, 4);
    int n = r < 6 ? 12 : 24;
    for (int i = 0; i < n; i++) { float a0 = i * 6.2831853f / n, a1 = (i + 1) * 6.2831853f / n; d2_line(x + cosf(a0) * r, y + sinf(a0) * r, x + cosf(a1) * r, y + sinf(a1) * r, c); }
    return 0;
}
static int l_circfill(lua_State *l) {
    ensure2d(); float x = F(l, 1), y = F(l, 2), r = F(l, 3); u32 c = col_arg(l, 4);
    int n = r < 6 ? 10 : 20;
    for (int i = 0; i < n; i++) { float a0 = i * 6.2831853f / n, a1 = (i + 1) * 6.2831853f / n; d2_tri(x, y, x + cosf(a0) * r, y + sinf(a0) * r, x + cosf(a1) * r, y + sinf(a1) * r, c); }
    return 0;
}
static int l_print(lua_State *l) {
    char b[48]; const char *s = text_arg(l, 1, b, sizeof b); ensure2d();
    d2_text(s, F(l, 2), F(l, 3), FO(l, 5, 1), col_arg(l, 4)); return 0;
}
static int l_print_center(lua_State *l) {
    char b[48]; const char *s = text_arg(l, 1, b, sizeof b); ensure2d();
    float sc = FO(l, 5, 1);
    d2_text(s, F(l, 2) - d2_text_w(s, sc) * 0.5f, F(l, 3) - 4 * sc, sc, col_arg(l, 4)); return 0;
}
static int l_print_wrap(lua_State *l) {
    const char *s = luaL_checkstring(l, 1); float x = F(l, 2), y = F(l, 3), w = F(l, 4); u32 c = col_arg(l, 5);
    ensure2d();
    int per = (int)(w / 7); if (per < 4) per = 4;
    char line[96]; int n = strlen(s), i = 0;
    while (i < n) {
        int len = n - i < per ? n - i : per;
        if (i + len < n) { int k = len; while (k > 0 && s[i + k] != ' ') k--; if (k > 0) len = k; }
        memcpy(line, s + i, len); line[len] = 0;
        d2_text(line, x, y, 1, c); y += 10; i += len; while (s[i] == ' ') i++;
    }
    return 0;
}
static int l_spr(lua_State *l) {
    SCache *s = sprite_get(luaL_checkstring(l, 1)); if (!s || !s->t) return 0;
    ensure2d();
    float u1 = s->w / (float)s->t->width, v1 = 1 - s->h / (float)s->t->height;
    d2_tex(s->t, F(l, 2), F(l, 3), s->w, s->h, 0, 1, u1, v1, 0xFFFFFFFF);
    return 0;
}
// spr_ext(name, x, y, scale_x, scale_y, rotation, flip_x, flip_y) - the 3DS Maker signature.
// A colour tint may follow as a 9th argument. Rotation is accepted but not drawn (only 0 is used).
static int l_spr_ext(lua_State *l) {
    SCache *s = sprite_get(luaL_checkstring(l, 1)); if (!s || !s->t) return 0;
    ensure2d();
    float sx = FO(l, 4, 1), sy = FO(l, 5, sx);
    float u0 = 0, v0 = 1, u1 = s->w / (float)s->t->width, v1 = 1 - s->h / (float)s->t->height;
    if (lua_toboolean(l, 7)) { float t = u0; u0 = u1; u1 = t; }
    if (lua_toboolean(l, 8)) { float t = v0; v0 = v1; v1 = t; }
    u32 c = lua_isnumber(l, 9) ? col_arg(l, 9) : 0xFFFFFFFF;
    float w = s->w * sx, h = s->h * sy, x = F(l, 2), y = F(l, 3);
    if (w < 0) { x += w; w = -w; float t = u0; u0 = u1; u1 = t; }
    if (h < 0) { y += h; h = -h; float t = v0; v0 = v1; v1 = t; }
    d2_tex(s->t, x, y, w, h, u0, v0, u1, v1, c);
    return 0;
}
static int l_clip(lua_State *l) { ensure2d(); d2_flush(); d2_clip(F(l, 1), F(l, 2), F(l, 3), F(l, 4)); return 0; }
static int l_clip_reset(lua_State *l) { d2_flush(); d2_clip_reset(); return 0; }

// ---------------------------------------------------------------- audio / save
static int l_sfx(lua_State *l) { sfx_play(luaL_checkstring(l, 1)); return 0; }
static int l_sfx_volume(lua_State *l) { sfx_volume(F(l, 1)); return 0; }
static int l_music_loop(lua_State *l) { music_loop(luaL_checkstring(l, 1)); return 0; }
static int l_music_volume(lua_State *l) { music_volume(F(l, 1)); return 0; }

#define SAVE_PATH "sdmc:/3ds/Left2Extract/save.txt"
static char skeys[32][32]; static double svals[32]; static int nsave = -1;
static void save_read(void) {
    nsave = 0; FILE *f = fopen(SAVE_PATH, "r"); if (!f) return;
    char k[64]; double v;
    while (nsave < 32 && fscanf(f, "%63s %lf", k, &v) == 2) { strncpy(skeys[nsave], k, 31); svals[nsave++] = v; }
    fclose(f);
}
static int l_save(lua_State *l) {
    if (nsave < 0) save_read();
    const char *k = luaL_checkstring(l, 1); double v = luaL_checknumber(l, 2);
    int i; for (i = 0; i < nsave; i++) if (!strcmp(skeys[i], k)) break;
    if (i == nsave && nsave < 32) { strncpy(skeys[nsave], k, 31); nsave++; }
    svals[i] = v;
    mkdir("sdmc:/3ds", 0777); mkdir("sdmc:/3ds/Left2Extract", 0777);
    FILE *f = fopen(SAVE_PATH, "w"); if (!f) return 0;
    for (int j = 0; j < nsave; j++) fprintf(f, "%s %.6f\n", skeys[j], svals[j]);
    fclose(f); return 0;
}
static int l_load(lua_State *l) {
    if (nsave < 0) save_read();
    const char *k = luaL_checkstring(l, 1);
    for (int i = 0; i < nsave; i++) if (!strcmp(skeys[i], k)) { double v = svals[i]; if (v == floor(v)) lua_pushinteger(l, (lua_Integer)v); else lua_pushnumber(l, v); return 1; }
    lua_pushinteger(l, 0); return 1;
}
static int l_save_exists(lua_State *l) {
    if (nsave < 0) save_read();
    const char *k = luaL_checkstring(l, 1);
    for (int i = 0; i < nsave; i++) if (!strcmp(skeys[i], k)) { lua_pushboolean(l, 1); return 1; }
    lua_pushboolean(l, 0); return 1;
}
static int l_tris(lua_State *l) { lua_pushinteger(l, eng_tris); return 1; }
static int l_snap(lua_State *l) { eng_snap(lua_toboolean(l, 1)); return 0; }

static const luaL_Reg API[] = {
    {"btn", l_btn}, {"btnp", l_btnp}, {"stick_x", l_stick_x}, {"cstick_x", l_cstick_x}, {"cstick_y", l_cstick_y}, {"flash", l_flash}, {"map_glass", l_map_glass}, {"char_muzzle", l_char_muzzle}, {"stick_y", l_stick_y}, {"touch_tap", l_touch_tap},
    {"camera", l_camera}, {"fog", l_fog}, {"fog_off", l_fog_off}, {"light", l_light},
    {"map_load", l_map_load}, {"map_draw", l_map_draw}, {"map_collide", l_map_collide}, {"map_raycast", l_map_raycast},
    {"model_draw", l_model_draw}, {"draw_char", l_draw_char}, {"last_muzzle", l_last_muzzle},
    {"billboard", l_billboard}, {"plane_tex", l_plane_tex}, {"world_to_screen", l_world_to_screen},
    {"cls", l_cls}, {"rgba", l_rgba}, {"rectfill", l_rectfill}, {"rect", l_rect}, {"line", l_line}, {"circ", l_circ}, {"circfill", l_circfill},
    {"print", l_print}, {"print_center", l_print_center}, {"print_wrap", l_print_wrap}, {"spr", l_spr}, {"spr_ext", l_spr_ext},
    {"clip", l_clip}, {"clip_reset", l_clip_reset},
    {"sfx", l_sfx}, {"sfx_volume", l_sfx_volume}, {"music_loop", l_music_loop}, {"music_volume", l_music_volume},
    {"save", l_save}, {"load", l_load}, {"save_exists", l_save_exists}, {"tris_drawn", l_tris}, {"vertex_snap", l_snap},
    {NULL, NULL}};

static void set_key(const char *n, u32 v) { lua_pushinteger(L, v); lua_setglobal(L, n); }

static char err_msg[256];
static bool call(const char *fn) {
    if (err_msg[0]) return false;
    lua_getglobal(L, fn);
    if (!lua_isfunction(L, -1)) { lua_pop(L, 1); return true; }
    if (lua_pcall(L, 0, 0, 0) != LUA_OK) {
        snprintf(err_msg, sizeof err_msg, "%s: %s", fn, lua_tostring(L, -1));
        lua_pop(L, 1); return false;
    }
    return true;
}

static const char *SCRIPTS[] = {"runtime", "world", "player", "infected", "director", "render", "hud", "menu", "mall", "credits", "throwables", "bots", "game", "patches", "coop", NULL};

int main(void) {
    romfsInit();
    bool irrst_ok = R_SUCCEEDED(irrstInit());
    osSetSpeedupEnable(true);           // New 3DS: 804 MHz + L2 cache
    eng_init();
    audio_init();
    L = luaL_newstate();
    luaL_openlibs(L);
    lua_pushglobaltable(L); luaL_setfuncs(L, API, 0); lua_pop(L, 1);
    net_register(L);
    set_key("KEY_A", KEY_A); set_key("KEY_B", KEY_B); set_key("KEY_X", KEY_X); set_key("KEY_Y", KEY_Y);
    set_key("KEY_L", KEY_L); set_key("KEY_R", KEY_R); set_key("KEY_ZL", KEY_ZL); set_key("KEY_ZR", KEY_ZR);
    set_key("KEY_START", KEY_START); set_key("KEY_SELECT", KEY_SELECT);
    set_key("KEY_UP", KEY_DUP); set_key("KEY_DOWN", KEY_DDOWN); set_key("KEY_LEFT", KEY_DLEFT); set_key("KEY_RIGHT", KEY_DRIGHT);
    for (int i = 0; SCRIPTS[i]; i++) {
        char p[64]; snprintf(p, sizeof p, "romfs:/scripts/%s.lua", SCRIPTS[i]);
        if (luaL_dofile(L, p) != LUA_OK) { snprintf(err_msg, sizeof err_msg, "%s", lua_tostring(L, -1)); break; }
    }
    world_preload("barracks");
    call("init");
    u64 last = osGetTime(); double acc = 0;
    while (aptMainLoop()) {
        u64 now = osGetTime(); acc += (double)(now - last); last = now;
        if (acc > 50) acc = 50;
        int steps = 0;
        // fixed 60 Hz game logic; render at whatever the GPU manages (catch up at most 2 steps)
        while (acc >= 16.6 || steps == 0) {
            hidScanInput(); if (irrst_ok) irrstScanInput();
            kdown = hidKeysDown(); kheld = hidKeysHeld(); hidTouchRead(&touch); hidCircleRead(&circ_); if (irrst_ok) hidCstickRead(&cstk_); else cstk_.dx = cstk_.dy = 0;
            if ((kheld & (KEY_START | KEY_SELECT)) == (KEY_START | KEY_SELECT) && (kheld & KEY_L) && (kheld & KEY_R)) goto quit;
            call("update");
            if (steps > 0) kdown = 0;
            acc -= 16.67; steps++;
            if (steps >= 2) { if (acc > 16.67) acc = 16.67; break; }
            if (acc < 16.6) break;
        }
        if (acc < 0) acc = 0;
        audio_update();
        eng_frame_begin();
        on_top = true; scr_w = 400;
        eng_target_top(clear_top);
        call("draw_top");
        if (err_msg[0]) { d2_begin(400, 240); d2_rect(0, 0, 400, 240, 0x200000FF); d2_text("SCRIPT ERROR", 8, 8, 2, 0xFF6060FF); d2_text("v" L2E_VERSION, 8, 28, 1, 0xC0C0C0FF); }
        on_top = false; scr_w = 320;
        eng_target_bottom(clear_bot);
        call("draw_bottom");
        if (err_msg[0]) {
            d2_begin(320, 240); d2_rect(0, 0, 320, 240, 0x200000FF);
            char line[48]; int n = strlen(err_msg), y = 8;
            for (int i = 0; i < n && y < 230; i += 44, y += 10) { snprintf(line, sizeof line, "%.44s", err_msg + i); d2_text(line, 4, y, 1, 0xFFFFFFFF); }
        }
        eng_frame_end();
    }
quit:
    net_shutdown();
    audio_exit();
    lua_close(L);
    if (irrst_ok) irrstExit();
    eng_exit();
    romfsExit();
    return 0;
}
