// Left2Extract native engine: citro3d renderer, model/texture loading, 2D HUD batcher
#include "engine.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "render_shbin.h"
#include "d2_shbin.h"
#include "world.h"

#define DISPLAY_TRANSFER_FLAGS \
    (GX_TRANSFER_FLIP_VERT(0) | GX_TRANSFER_OUT_TILED(0) | GX_TRANSFER_RAW_COPY(0) | \
     GX_TRANSFER_IN_FORMAT(GX_TRANSFER_FMT_RGBA8) | GX_TRANSFER_OUT_FORMAT(GX_TRANSFER_FMT_RGB8) | \
     GX_TRANSFER_SCALING(GX_TRANSFER_SCALE_NO))

static C3D_RenderTarget *top, *bot;
static DVLB_s *vsh_dvlb, *d2_dvlb;
static shaderProgram_s prog, d2prog;
static int u_proj, u_mv, u_light, u_lclr, u_amb, u_snap, u2_proj, u_bake, u_pl0p, u_pl0c, u_pl1p, u_pl1c;
static C3D_Mtx m_proj, m_view, m_proj_flat;
static V3 light_world = {-0.4f, -1, -0.5f};
static float cam_near = 0.3f, cam_far = 60.f, cam_tanx, cam_tany;
static C3D_FVec light_view;
static float light_amb = 0.45f, light_diff = 0.7f;
static float amb_c[3] = {0.45f, 0.45f, 0.45f}, diff_c[3] = {0.7f, 0.7f, 0.7f};
typedef struct { V3 p; float r, g, b, rad; bool on; } PLight;
static PLight flash;       // dynamic muzzle-flash light
static int lit_mode = -1;  // 0 models, 1 map batches (baked), 2 unlit quads
static int attr_mode = -1;

static bool snap_on = true;
static int cur_w = 400;
int eng_tris;
static int q3n;

// 2D batch
typedef struct { float x, y, u, v; u8 r, g, b, a; } D2V;
#define D2_MAX 6144
static D2V *d2buf; static int d2n, d2start;
static C3D_Tex *d2tex_cur, white_tex, font_tex;
static bool font_ok;

void eng_bind3d(void);
static bool fog_on; static u32 fog_col; static float fog_s, fog_e;
static void apply_fog(void);

void eng_init(void) {
    gfxInitDefault();
    C3D_Init(C3D_DEFAULT_CMDBUF_SIZE * 2);
    top = C3D_RenderTargetCreate(240, 400, GPU_RB_RGBA8, GPU_RB_DEPTH24_STENCIL8);
    C3D_RenderTargetSetOutput(top, GFX_TOP, GFX_LEFT, DISPLAY_TRANSFER_FLAGS);
    bot = C3D_RenderTargetCreate(240, 320, GPU_RB_RGBA8, GPU_RB_DEPTH24_STENCIL8);
    C3D_RenderTargetSetOutput(bot, GFX_BOTTOM, GFX_LEFT, DISPLAY_TRANSFER_FLAGS);

    vsh_dvlb = DVLB_ParseFile((u32 *)render_shbin, render_shbin_size);
    shaderProgramInit(&prog); shaderProgramSetVsh(&prog, &vsh_dvlb->DVLE[0]);
    u_proj = shaderInstanceGetUniformLocation(prog.vertexShader, "projection");
    u_mv = shaderInstanceGetUniformLocation(prog.vertexShader, "modelView");
    u_light = shaderInstanceGetUniformLocation(prog.vertexShader, "lightVec");
    u_lclr = shaderInstanceGetUniformLocation(prog.vertexShader, "lightClr");
    u_amb = shaderInstanceGetUniformLocation(prog.vertexShader, "ambient");
    u_snap = shaderInstanceGetUniformLocation(prog.vertexShader, "snap");
    u_bake = shaderInstanceGetUniformLocation(prog.vertexShader, "bake");
    u_pl0p = shaderInstanceGetUniformLocation(prog.vertexShader, "pl0pos");
    u_pl0c = shaderInstanceGetUniformLocation(prog.vertexShader, "pl0clr");
    u_pl1p = shaderInstanceGetUniformLocation(prog.vertexShader, "pl1pos");
    u_pl1c = shaderInstanceGetUniformLocation(prog.vertexShader, "pl1clr");
    d2_dvlb = DVLB_ParseFile((u32 *)d2_shbin, d2_shbin_size);
    shaderProgramInit(&d2prog); shaderProgramSetVsh(&d2prog, &d2_dvlb->DVLE[0]);
    u2_proj = shaderInstanceGetUniformLocation(d2prog.vertexShader, "projection");

    d2buf = linearAlloc(sizeof(D2V) * D2_MAX);
    C3D_TexInit(&white_tex, 8, 8, GPU_RGBA8);
    u32 *w = (u32 *)white_tex.data; for (int i = 0; i < 64; i++) w[i] = 0xFFFFFFFF;
    C3D_TexFlush(&white_tex);
    C3D_Tex *f = tex_load("romfs:/ui/font.l2t");
    if (f) { font_tex = *f; free(f); font_ok = true; }
    C3D_CullFace(GPU_CULL_BACK_CCW);
}

void eng_exit(void) {
    shaderProgramFree(&prog); DVLB_Free(vsh_dvlb);
    shaderProgramFree(&d2prog); DVLB_Free(d2_dvlb);
    C3D_Fini(); gfxExit();
}

void eng_frame_begin(void) { eng_tris = 0; d2n = d2start = 0; q3n = 0; C3D_FrameBegin(C3D_FRAME_SYNCDRAW); }
void eng_frame_end(void) { d2_flush(); C3D_FrameEnd(0); }

void eng_target_top(u32 c) {
    d2_flush();
    C3D_RenderTargetClear(top, C3D_CLEAR_ALL, c, 0);
    C3D_FrameDrawOn(top); cur_w = 400;
    eng_bind3d();
}
void eng_target_bottom(u32 c) {
    d2_flush();
    C3D_RenderTargetClear(bot, C3D_CLEAR_ALL, c, 0);
    C3D_FrameDrawOn(bot); cur_w = 320;
    eng_bind3d();
}

bool eng_mode3d;
static void set_attr(int m) {
    if (attr_mode == m) return;
    attr_mode = m;
    C3D_AttrInfo *a = C3D_GetAttrInfo(); AttrInfo_Init(a);
    AttrInfo_AddLoader(a, 0, GPU_FLOAT, 3); AttrInfo_AddLoader(a, 1, GPU_FLOAT, 2); AttrInfo_AddLoader(a, 2, GPU_FLOAT, 3);
    if (m == 1) AttrInfo_AddLoader(a, 3, GPU_UNSIGNED_BYTE, 4);
    else { AttrInfo_AddFixed(a, 3); C3D_FixedAttribSet(3, 0, 0, 0, 0); }
}
static void upload_pl(int u_p, int u_c, const PLight *L) {
    if (!L || !L->on) { C3D_FVUnifSet(GPU_VERTEX_SHADER, u_p, 0, -1000, 0, 1); C3D_FVUnifSet(GPU_VERTEX_SHADER, u_c, 0, 0, 0, 0); return; }
    C3D_FVec v = Mtx_MultiplyFVec4(&m_view, FVec4_New(L->p.x, L->p.y, L->p.z, 1));
    C3D_FVUnifSet(GPU_VERTEX_SHADER, u_p, v.x, v.y, v.z, 1.f / L->rad);
    C3D_FVUnifSet(GPU_VERTEX_SHADER, u_c, L->r, L->g, L->b, 0);
}
// The PS1 vertex wobble is for characters and props only. Snapping the map moved each vertex without
// moving its depth, so floors, rugs and decals lying close together fought and neighbouring pieces
// opened cracks as the camera moved.
static void set_snap(bool on) {
    static const float g = 120.f;
    if (on) C3D_FVUnifSet(GPU_VERTEX_SHADER, u_snap, g, 1.f / g, 1.f, 0);
    else C3D_FVUnifSet(GPU_VERTEX_SHADER, u_snap, 0, 0, 0, 0);
}
static void set_lit(int m) {
    if (lit_mode == m) return;
    lit_mode = m;
    set_snap(snap_on && m == 0);
    if (m == 2) {
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_amb, 1, 1, 1, 1);
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_lclr, 0, 0, 0, 0);
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_bake, 0, 0, 0, 0);
        upload_pl(u_pl0p, u_pl0c, NULL); upload_pl(u_pl1p, u_pl1c, NULL);
        return;
    }
    if (m == 1) {
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_amb, 0, 0, 0, 1);
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_lclr, 0, 0, 0, 0);
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_bake, 2.f / 255.f, 0, 0, 0);
    } else {
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_amb, amb_c[0], amb_c[1], amb_c[2], 1);
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_lclr, diff_c[0], diff_c[1], diff_c[2], 0);
        C3D_FVUnifSet(GPU_VERTEX_SHADER, u_bake, 0, 0, 0, 0);
    }
    upload_pl(u_pl0p, u_pl0c, &flash);
    upload_pl(u_pl1p, u_pl1c, NULL);
}
void eng_flash(V3 p, float r, float g, float b, float rad) { flash = (PLight){p, r, g, b, rad, rad > 0}; lit_mode = -1; }
void eng_flash_off(void) { flash.on = false; lit_mode = -1; }

void eng_bind3d(void) {
    d2_flush();
    eng_mode3d = true;
    C3D_BindProgram(&prog);
    attr_mode = -1; lit_mode = -1;
    set_attr(0);
    C3D_TexEnv *env = C3D_GetTexEnv(0); C3D_TexEnvInit(env);
    C3D_TexEnvSrc(env, C3D_Both, GPU_TEXTURE0, GPU_PRIMARY_COLOR, 0);
    C3D_TexEnvFunc(env, C3D_Both, GPU_MODULATE);
    C3D_TexEnvScale(env, C3D_RGB, GPU_TEVSCALE_2);
    for (int i = 1; i < 6; i++) C3D_TexEnvInit(C3D_GetTexEnv(i));
    C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_ALL);
    C3D_AlphaTest(true, GPU_GREATER, 0x40);
    C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA);
    C3D_CullFace(GPU_CULL_BACK_CCW);
    C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, u_proj, &m_proj);
    C3D_FVUnifSet(GPU_VERTEX_SHADER, u_light, light_view.x, light_view.y, light_view.z, 0);
    set_lit(0);
    apply_fog();
}

static V3 cam_eye, cam_at, cam_fwd, cam_right, cam_up;
void eng_camera(V3 eye, V3 at, float fov, float zn, float zf) {
    cam_near = zn; cam_far = zf;
    float aspect = cur_w / 240.f;
    Mtx_PerspTilt(&m_proj, C3D_AngleFromDegrees(fov), aspect, zn, zf, false);
    Mtx_LookAt(&m_view, FVec3_New(eye.x, eye.y, eye.z), FVec3_New(at.x, at.y, at.z), FVec3_New(0, 1, 0), false);
    C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, u_proj, &m_proj);
    cam_eye = eye; cam_at = at;
    float fx = at.x - eye.x, fy = at.y - eye.y, fz = at.z - eye.z, fl = sqrtf(fx * fx + fy * fy + fz * fz);
    cam_fwd = (V3){fx / fl, fy / fl, fz / fl};
    cam_right = (V3){-cam_fwd.z, 0, cam_fwd.x};
    float rl = sqrtf(cam_right.x * cam_right.x + cam_right.z * cam_right.z); cam_right.x /= rl; cam_right.z /= rl;
    cam_up = (V3){cam_right.y * cam_fwd.z - cam_right.z * cam_fwd.y, cam_right.z * cam_fwd.x - cam_right.x * cam_fwd.z, cam_right.x * cam_fwd.y - cam_right.y * cam_fwd.x};
    cam_tany = tanf(C3D_AngleFromDegrees(fov) * 0.5f); cam_tanx = cam_tany * aspect;
    Mtx_Persp(&m_proj_flat, C3D_AngleFromDegrees(fov), aspect, zn, zf, false);
    apply_fog();
    // light direction is stored in world space; re-express it for the new view
    { float a[3], b[3]; memcpy(a, amb_c, 12); memcpy(b, diff_c, 12); eng_light_rgb(light_world, a, b); }
}

bool eng_world_to_screen(V3 p, float *sx, float *sy) {
    C3D_FVec v = FVec4_New(p.x, p.y, p.z, 1);
    v = Mtx_MultiplyFVec4(&m_view, v);
    v = Mtx_MultiplyFVec4(&m_proj_flat, v);
    if (v.w <= 0.01f) return false;
    float nx = v.x / v.w, ny = v.y / v.w;
    *sx = (nx * 0.5f + 0.5f) * cur_w; *sy = (0.5f - ny * 0.5f) * 240.f;
    return nx > -1.2f && nx < 1.2f && ny > -1.3f && ny < 1.3f;
}

bool eng_visible(V3 c, float r) {
    float dx = c.x - cam_eye.x, dy = c.y - cam_eye.y, dz = c.z - cam_eye.z;
    float z = dx * cam_fwd.x + dy * cam_fwd.y + dz * cam_fwd.z;
    if (z < cam_near - r || z > cam_far + r) return false;
    float x = dx * cam_right.x + dy * cam_right.y + dz * cam_right.z;
    float y = dx * cam_up.x + dy * cam_up.y + dz * cam_up.z;
    if (fabsf(x) > z * cam_tanx + r * 1.3f) return false;
    if (fabsf(y) > z * cam_tany + r * 1.3f) return false;
    return true;
}

static void apply_fog(void) {
    if (!fog_on) { C3D_FogGasMode(GPU_NO_FOG, GPU_PLAIN_DENSITY, false); return; }
    static C3D_FogLut lut;
    float data[256];
    for (int i = 0; i <= 128; i++) {
        float z = FogLut_CalcZ(i / 128.0f, cam_near, cam_far);
        float v = (fog_e - z) / (fog_e - fog_s);
        if (v < 0) v = 0;
        if (v > 1) v = 1;
        if (i < 128) data[i] = v;
        if (i > 0) data[i + 127] = v - data[i - 1];
    }
    FogLut_FromArray(&lut, data);
    C3D_FogGasMode(GPU_FOG, GPU_PLAIN_DENSITY, false);
    C3D_FogColor(((fog_col >> 16) & 0xFF) | (fog_col & 0xFF00) | ((fog_col & 0xFF) << 16));
    C3D_FogLutBind(&lut);
}
void eng_fog(u32 color, float start, float end) { fog_on = true; fog_col = color; fog_s = start; fog_e = end; apply_fog(); }
void eng_fog_off(void) { fog_on = false; apply_fog(); }

void eng_light_rgb(V3 d, const float amb[3], const float diff[3]) {
    light_world = d;
    float l = sqrtf(d.x * d.x + d.y * d.y + d.z * d.z);
    C3D_FVec w = FVec4_New(-d.x / l, -d.y / l, -d.z / l, 0);
    light_view = Mtx_MultiplyFVec4(&m_view, w);
    memcpy(amb_c, amb, 12); memcpy(diff_c, diff, 12);
    light_amb = amb[1]; light_diff = diff[1];
    C3D_FVUnifSet(GPU_VERTEX_SHADER, u_light, light_view.x, light_view.y, light_view.z, 0);
    lit_mode = -1;
    if (eng_mode3d) set_lit(0);
}
void eng_light(V3 d, float amb, float diff) {
    float a[3] = {amb, amb, amb}, b[3] = {diff, diff, diff};
    eng_light_rgb(d, a, b);
}
void eng_snap(bool on) { snap_on = on; }

// ---------------------------------------------------------------- assets
static void *read_file(const char *path, size_t *sz) {
    FILE *f = fopen(path, "rb"); if (!f) return NULL;
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    void *b = malloc(n); if (fread(b, 1, n, f) != (size_t)n) { free(b); fclose(f); return NULL; }
    fclose(f); if (sz) *sz = n; return b;
}

C3D_Tex *tex_load(const char *path) {
    size_t n; u8 *b = read_file(path, &n);
    if (!b || memcmp(b, "L2T1", 4)) { free(b); return NULL; }
    u16 w = *(u16 *)(b + 4), h = *(u16 *)(b + 6), fmt = *(u16 *)(b + 8);
    C3D_Tex *t = malloc(sizeof(C3D_Tex));
    C3D_TexInit(t, w, h, fmt == 2 ? GPU_RGBA8 : fmt == 1 ? GPU_RGBA5551 : GPU_RGB565);
    C3D_TexUpload(t, b + 16);
    C3D_TexSetFilter(t, GPU_NEAREST, GPU_NEAREST);
    C3D_TexSetWrap(t, GPU_REPEAT, GPU_REPEAT);
    free(b);
    return t;
}

typedef struct { char name[32]; C3D_Tex *t; } TexCache;
static TexCache texcache[96]; static int ntex;
static C3D_Tex *tex_get(const char *name) {
    for (int i = 0; i < ntex; i++) if (!strcmp(texcache[i].name, name)) return texcache[i].t;
    char p[96]; snprintf(p, sizeof p, "romfs:/mdl/%s.l2t", name);
    C3D_Tex *t = tex_load(p);
    if (ntex < 96) { strncpy(texcache[ntex].name, name, 31); texcache[ntex++].t = t; }
    return t;
}

Model *mdl_load(const char *path) {
    size_t n; u8 *b = read_file(path, &n);
    if (!b || memcmp(b, "L2M1", 4)) { free(b); return NULL; }
    Model *m = calloc(1, sizeof(Model));
    m->nparts = *(u32 *)(b + 4); if (m->nparts > MAX_PARTS) m->nparts = MAX_PARTS;
    char tex[33] = {0}; memcpy(tex, b + 8, 32);
    m->tex = tex[0] ? tex_get(tex) : NULL;
    u8 *p = b + 40;
    for (int k = 0; k < 3; k++) { m->rmin[k] = 1e9f; m->rmax[k] = -1e9f; }
    for (int i = 0; i < m->nparts; i++) {
        Part *q = &m->parts[i];
        memcpy(q->name, p, 24); p += 24;
        q->parent = *(s16 *)p; q->nverts = *(u16 *)(p + 2); q->nidx = *(u32 *)(p + 4); p += 8;
        memcpy(q->joint, p, 12); memcpy(q->bmin, p + 12, 12); memcpy(q->bmax, p + 24, 12); p += 36;
        size_t vb = q->nverts * 32, ib = q->nidx * 2;
        q->vbo = linearAlloc(vb > 0 ? vb : 32); memcpy(q->vbo, p, vb); p += vb;
        q->ibo = linearAlloc(ib > 0 ? ib : 4); memcpy(q->ibo, p, ib); p += ib + ((q->nidx & 1) ? 2 : 0);
        GSPGPU_FlushDataCache(q->vbo, vb); GSPGPU_FlushDataCache(q->ibo, ib);
        // accumulate rough bounds in model space (joint offsets summed up the chain)
        float o[3] = {0, 0, 0}; for (int j = i; j >= 0; j = m->parts[j].parent) { o[0] += m->parts[j].joint[0]; o[1] += m->parts[j].joint[1]; o[2] += m->parts[j].joint[2]; if (m->parts[j].parent < 0) break; }
        if (q->nverts) for (int k = 0; k < 3; k++) { if (q->bmin[k] + o[k] < m->rmin[k]) m->rmin[k] = q->bmin[k] + o[k]; if (q->bmax[k] + o[k] > m->rmax[k]) m->rmax[k] = q->bmax[k] + o[k]; }
    }
    free(b);
    return m;
}

void mdl_free(Model *m) {
    if (!m) return;
    for (int i = 0; i < m->nparts; i++) { linearFree(m->parts[i].vbo); linearFree(m->parts[i].ibo); }
    free(m);
}

int mdl_part(const Model *m, const char *name) {
    for (int i = 0; i < m->nparts; i++) if (!strcmp(m->parts[i].name, name)) return i;
    return -1;
}

int mdl_draw_mtx(const Model *m, const C3D_Mtx *root, const PartPose *pose, u32 skipmask, C3D_Mtx *outw) {
    if (!m) return 0;
    if (!eng_mode3d) eng_bind3d();
    if (m->tex) C3D_TexBind(0, m->tex); else C3D_TexBind(0, &white_tex);
    set_attr(0); set_lit(0);
    {   // nearest street lamp lights the character / prop
        float lp[7];
        if (world_nearest_light(root->r[0].w, root->r[1].w, root->r[2].w, lp)) {
            PLight L = {{lp[0], lp[1], lp[2]}, lp[3] * 1.4f, lp[4] * 1.4f, lp[5] * 1.4f, lp[6] * 1.1f, true};
            upload_pl(u_pl1p, u_pl1c, &L); lit_mode = 3;   // force a re-upload next time
        }
    }
    C3D_Mtx world[MAX_PARTS];
    int drawn = 0;
    for (int i = 0; i < m->nparts; i++) {
        const Part *q = &m->parts[i];
        C3D_Mtx w = q->parent >= 0 ? world[q->parent] : *root;
        Mtx_Translate(&w, q->joint[0], q->joint[1], q->joint[2], true);
        if (pose) { Mtx_RotateY(&w, pose[i].ry, true); Mtx_RotateX(&w, pose[i].rx, true); Mtx_RotateZ(&w, pose[i].rz, true); }
        world[i] = w;
        if (outw) outw[i] = w;
        if (!q->nidx || (skipmask & (1u << i))) continue;
        C3D_Mtx mv; Mtx_Multiply(&mv, &m_view, &w);
        C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, u_mv, &mv);
        C3D_BufInfo *bi = C3D_GetBufInfo(); BufInfo_Init(bi); BufInfo_Add(bi, q->vbo, 32, 3, 0x210);
        C3D_DrawElements(GPU_TRIANGLES, q->nidx, C3D_UNSIGNED_SHORT, q->ibo);
        drawn += q->nidx / 3;
    }
    eng_tris += drawn;
    return drawn;
}

float mdl_radius(const Model *m, V3 *ctr) {
    float rx = (m->rmax[0] - m->rmin[0]), ry = (m->rmax[1] - m->rmin[1]), rz = (m->rmax[2] - m->rmin[2]);
    ctr->x = (m->rmin[0] + m->rmax[0]) * 0.5f; ctr->y = (m->rmin[1] + m->rmax[1]) * 0.5f; ctr->z = (m->rmin[2] + m->rmax[2]) * 0.5f;
    return 0.5f * sqrtf(rx * rx + ry * ry + rz * rz);
}

int mdl_draw(const Model *m, V3 pos, float yaw, float pitch, float roll, float scale, const PartPose *pose) {
    if (!m) return 0;
    V3 c; float rad = mdl_radius(m, &c) * scale;
    if (!eng_visible((V3){pos.x + c.x * scale, pos.y + c.y * scale, pos.z + c.z * scale}, rad + 0.5f)) return 0;
    C3D_Mtx root; Mtx_Identity(&root);
    Mtx_Translate(&root, pos.x, pos.y, pos.z, true);
    Mtx_RotateY(&root, yaw, true); Mtx_RotateX(&root, pitch, true); Mtx_RotateZ(&root, roll, true);
    Mtx_Scale(&root, scale, scale, scale);
    return mdl_draw_mtx(m, &root, pose, 0, NULL);
}

// raw mesh batch (maps): vbo 32-byte vertices, u16 indices, identity model matrix
void eng_draw_batch(C3D_Tex *t, void *vbo, u16 *ibo, int nidx) {
    if (!eng_mode3d) eng_bind3d();
    set_attr(1); set_lit(1);
    C3D_TexBind(0, t ? t : &white_tex);
    C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, u_mv, &m_view);
    C3D_BufInfo *bi = C3D_GetBufInfo(); BufInfo_Init(bi); BufInfo_Add(bi, vbo, 36, 4, 0x3210);
    C3D_DrawElements(GPU_TRIANGLES, nidx, C3D_UNSIGNED_SHORT, ibo);
    eng_tris += nidx / 3;
}

// textured quads in the world (billboards, decals): unlit, alpha blended, no depth write
#define Q3_MAX 512
typedef struct { float x, y, z, u, v, nx, ny, nz; } V8;
static V8 *q3buf;
void eng_quad3d(C3D_Tex *t, const V3 p[4], float u0, float v0, float u1, float v1, bool additive) {
    if (!q3buf) q3buf = linearAlloc(sizeof(V8) * 6 * Q3_MAX);
    if (q3n >= Q3_MAX) return;
    if (!eng_mode3d) eng_bind3d();
    V8 *o = q3buf + q3n * 6; q3n++;
    float uu[4] = {u0, u1, u1, u0}, vv[4] = {v0, v0, v1, v1};
    int ord[6] = {0, 3, 1, 1, 3, 2};
    for (int k = 0; k < 6; k++) { int i = ord[k]; o[k] = (V8){p[i].x, p[i].y, p[i].z, uu[i], vv[i], 0, 1, 0}; }
    GSPGPU_FlushDataCache(o, sizeof(V8) * 6);
    C3D_TexBind(0, t);
    C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, u_mv, &m_view);
    set_attr(0); set_lit(2);
    C3D_CullFace(GPU_CULL_NONE);
    C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_COLOR);
    C3D_AlphaTest(true, GPU_GREATER, 0x02);
    if (additive) C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE, GPU_SRC_ALPHA, GPU_ONE);
    C3D_BufInfo *bi = C3D_GetBufInfo(); BufInfo_Init(bi); BufInfo_Add(bi, o, sizeof(V8), 3, 0x210);
    C3D_DrawArrays(GPU_TRIANGLES, 0, 6);
    // restore
    C3D_AlphaBlend(GPU_BLEND_ADD, GPU_BLEND_ADD, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA, GPU_SRC_ALPHA, GPU_ONE_MINUS_SRC_ALPHA);
    C3D_AlphaTest(true, GPU_GREATER, 0x40);
    C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_ALL);
    C3D_CullFace(GPU_CULL_BACK_CCW);
}
// translucent map glass: blended, no depth write, both faces
void eng_glass_begin(void) {
    if (!eng_mode3d) eng_bind3d();
    C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_COLOR);
    C3D_AlphaTest(true, GPU_GREATER, 0x04);
    C3D_CullFace(GPU_CULL_NONE);
}
void eng_glass_end(void) {
    C3D_AlphaTest(true, GPU_GREATER, 0x40);
    C3D_DepthTest(true, GPU_GREATER, GPU_WRITE_ALL);
    C3D_CullFace(GPU_CULL_BACK_CCW);
}
V3 eng_cam_right(void) { return cam_right; }
V3 eng_cam_up(void) { return cam_up; }
V3 eng_cam_eye(void) { return cam_eye; }

// ---------------------------------------------------------------- 2D
static int d2w, d2h;
void d2_begin(int w, int h) {
    d2_flush();
    eng_mode3d = false;
    d2w = w; d2h = h;
    C3D_BindProgram(&d2prog);
    C3D_AttrInfo *a = C3D_GetAttrInfo(); AttrInfo_Init(a);
    AttrInfo_AddLoader(a, 0, GPU_FLOAT, 2); AttrInfo_AddLoader(a, 1, GPU_FLOAT, 2); AttrInfo_AddLoader(a, 2, GPU_UNSIGNED_BYTE, 4);
    C3D_Mtx p; Mtx_OrthoTilt(&p, 0, w, h, 0, -1, 1, true);
    C3D_FVUnifMtx4x4(GPU_VERTEX_SHADER, u2_proj, &p);
    C3D_DepthTest(false, GPU_ALWAYS, GPU_WRITE_COLOR);
    C3D_CullFace(GPU_CULL_NONE);
    C3D_FogGasMode(GPU_NO_FOG, GPU_PLAIN_DENSITY, false);
    C3D_AlphaTest(true, GPU_GREATER, 0x08);
    C3D_TexEnv *env = C3D_GetTexEnv(0); C3D_TexEnvInit(env);
    C3D_TexEnvSrc(env, C3D_Both, GPU_TEXTURE0, GPU_PRIMARY_COLOR, 0);
    C3D_TexEnvFunc(env, C3D_Both, GPU_MODULATE);
    d2tex_cur = NULL;
}

void d2_flush(void) {
    if (d2n > d2start && d2tex_cur) {
        GSPGPU_FlushDataCache(d2buf + d2start, (d2n - d2start) * sizeof(D2V));
        C3D_TexBind(0, d2tex_cur);
        C3D_BufInfo *bi = C3D_GetBufInfo(); BufInfo_Init(bi); BufInfo_Add(bi, d2buf + d2start, sizeof(D2V), 3, 0x210);
        C3D_DrawArrays(GPU_TRIANGLES, 0, d2n - d2start);
    }
    d2start = d2n;
}

static float clipx0 = -1e9, clipy0 = -1e9, clipx1 = 1e9, clipy1 = 1e9;
void d2_clip(float x, float y, float w, float h) { clipx0 = x; clipy0 = y; clipx1 = x + w; clipy1 = y + h; }
void d2_clip_reset(void) { clipx0 = clipy0 = -1e9f; clipx1 = clipy1 = 1e9f; }
static void quad(C3D_Tex *t, float x, float y, float w, float h, float u0, float v0, float u1, float v1, u32 c) {
    if (w < 0) { x += w; w = -w; float s = u0; u0 = u1; u1 = s; }
    if (h < 0) { y += h; h = -h; float s = v0; v0 = v1; v1 = s; }
    if (x < clipx0) { float k = (clipx0 - x) / w; if (k >= 1) return; u0 += (u1 - u0) * k; w -= clipx0 - x; x = clipx0; }
    if (y < clipy0) { float k = (clipy0 - y) / h; if (k >= 1) return; v0 += (v1 - v0) * k; h -= clipy0 - y; y = clipy0; }
    if (x + w > clipx1) { float k = (x + w - clipx1) / w; if (k >= 1) return; u1 -= (u1 - u0) * k / (1 - 0) * 1; w = clipx1 - x; }
    if (y + h > clipy1) { float k = (y + h - clipy1) / h; if (k >= 1) return; v1 -= (v1 - v0) * k; h = clipy1 - y; }
    if (w <= 0 || h <= 0) return;
    if (t != d2tex_cur) { d2_flush(); d2tex_cur = t; }
    if (d2n + 6 > D2_MAX) return;
    u8 r = c >> 24, g = c >> 16, b = c >> 8, a = c;
    D2V q[4] = {{x, y, u0, v0, r, g, b, a}, {x + w, y, u1, v0, r, g, b, a}, {x, y + h, u0, v1, r, g, b, a}, {x + w, y + h, u1, v1, r, g, b, a}};
    d2buf[d2n++] = q[0]; d2buf[d2n++] = q[2]; d2buf[d2n++] = q[1];
    d2buf[d2n++] = q[1]; d2buf[d2n++] = q[2]; d2buf[d2n++] = q[3];
}
void d2_rect(float x, float y, float w, float h, u32 c) { quad(&white_tex, x, y, w, h, 0, 0, 1, 1, c); }
void d2_tri(float x0, float y0, float x1, float y1, float x2, float y2, u32 c) {
    if (&white_tex != d2tex_cur) { d2_flush(); d2tex_cur = &white_tex; }
    if (d2n + 3 > D2_MAX) return;
    u8 r = c >> 24, g = c >> 16, b = c >> 8, a = c;
    d2buf[d2n++] = (D2V){x0, y0, 0.5f, 0.5f, r, g, b, a};
    d2buf[d2n++] = (D2V){x1, y1, 0.5f, 0.5f, r, g, b, a};
    d2buf[d2n++] = (D2V){x2, y2, 0.5f, 0.5f, r, g, b, a};
}
void d2_line(float x0, float y0, float x1, float y1, u32 c) {
    float dx = x1 - x0, dy = y1 - y0, l = sqrtf(dx * dx + dy * dy);
    if (l < 0.01f) return;
    float nx = -dy / l * 0.6f, ny = dx / l * 0.6f;
    d2_tri(x0 - nx, y0 - ny, x1 - nx, y1 - ny, x1 + nx, y1 + ny, c);
    d2_tri(x0 - nx, y0 - ny, x1 + nx, y1 + ny, x0 + nx, y0 + ny, c);
}
void d2_tex(C3D_Tex *t, float x, float y, float w, float h, float u0, float v0, float u1, float v1, u32 c) { quad(t, x, y, w, h, u0, v0, u1, v1, c); }

// font: 128x64, 16x8 grid of 8x8 cells starting at ASCII 32; texcoord origin bottom-left
void d2_text(const char *s, float x, float y, float sc, u32 c) {
    if (!font_ok) return;
    float x0 = x;
    for (; *s; s++) {
        unsigned ch = (unsigned char)*s;
        if (ch == '\n') { y += 9 * sc; x = x0; continue; }
        if (ch < 32 || ch > 127) ch = '?';
        int i = ch - 32, cx = i % 16, cy = i / 16;
        float u0 = cx * 8 / 128.f, u1 = (cx * 8 + 8) / 128.f;
        float v0 = 1 - cy * 8 / 64.f, v1 = 1 - (cy * 8 + 8) / 64.f;
        if (ch != ' ') quad(&font_tex, x, y, 8 * sc, 8 * sc, u0, v0, u1, v1, c);
        x += 7 * sc;
    }
}
float d2_text_w(const char *s, float sc) { return strlen(s) * 7 * sc; }
