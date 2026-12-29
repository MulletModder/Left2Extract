// Left2Extract native: maps (.l2w visual chunks, .l2c collision grid), collision and raycasts
#include "engine.h"
#include "world.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

typedef struct { int tex, flags; int nidx; void *vbo; u16 *ibo; } Sub;
typedef struct { int layer; float bmin[3], bmax[3]; int nsub; Sub *subs; } Chunk;
typedef struct {
    char name[32];
    int ntex; C3D_Tex **tex;
    int nchunk; Chunk *chunks;
    int nlight; float *lights;   // 7 floats: x y z r g b radius
    // collision
    float x0, z0, cell; int nx, nz, ntri;
    float *tri;           // 12 floats per triangle: 3 verts + normal
    u32 *cells;           // nx*nz pairs (offset, count)
    u32 *list;
    u32 *stamp; u32 stampv;
} Map;

static Map *maps[8]; static int nmaps;
static Map *cur;          // the map used for collision

static void *read_all(const char *path, size_t *sz) {
    FILE *f = fopen(path, "rb"); if (!f) return NULL;
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    void *b = malloc(n);
    if (fread(b, 1, n, f) != (size_t)n) { free(b); fclose(f); return NULL; }
    fclose(f); if (sz) *sz = n; return b;
}

static Map *map_get(const char *name) {
    for (int i = 0; i < nmaps; i++) if (!strcmp(maps[i]->name, name)) return maps[i];
    char p[96];
    Map *m = calloc(1, sizeof(Map)); strncpy(m->name, name, 31);
    snprintf(p, sizeof p, "romfs:/map/%s.l2w", name);
    u8 *b = read_all(p, NULL);
    if (b && !memcmp(b, "L2W2", 4)) {
        u8 *q = b + 4;
        m->ntex = *(u32 *)q; q += 4;
        m->tex = calloc(m->ntex, sizeof(C3D_Tex *));
        for (int i = 0; i < m->ntex; i++) {
            char tn[33] = {0}; memcpy(tn, q, 32); q += 32;
            snprintf(p, sizeof p, "romfs:/map/tex/%s.l2t", tn);
            m->tex[i] = tex_load(p);
        }
        m->nchunk = *(u32 *)q; q += 4;
        m->chunks = calloc(m->nchunk, sizeof(Chunk));
        for (int c = 0; c < m->nchunk; c++) {
            Chunk *ch = &m->chunks[c];
            ch->layer = *(s32 *)q; memcpy(ch->bmin, q + 4, 12); memcpy(ch->bmax, q + 16, 12); q += 28;
            ch->nsub = *(u32 *)q; q += 4;
            ch->subs = calloc(ch->nsub, sizeof(Sub));
            for (int s = 0; s < ch->nsub; s++) {
                Sub *sb = &ch->subs[s];
                sb->tex = *(u16 *)q; sb->flags = *(u16 *)(q + 2); u32 nv = *(u32 *)(q + 4); sb->nidx = *(u32 *)(q + 8); q += 12;
                sb->vbo = linearAlloc(nv * 36); memcpy(sb->vbo, q, nv * 36); q += nv * 36;
                sb->ibo = linearAlloc(sb->nidx * 2 + 4); memcpy(sb->ibo, q, sb->nidx * 2); q += sb->nidx * 2 + ((sb->nidx & 1) ? 2 : 0);
                GSPGPU_FlushDataCache(sb->vbo, nv * 36); GSPGPU_FlushDataCache(sb->ibo, sb->nidx * 2);
            }
        }
        m->nlight = *(u32 *)q; q += 4;
        if (m->nlight) { m->lights = malloc(m->nlight * 28); memcpy(m->lights, q, m->nlight * 28); }
    }
    free(b);
    snprintf(p, sizeof p, "romfs:/map/%s.l2c", name);
    b = read_all(p, NULL);
    if (b && !memcmp(b, "L2C1", 4)) {
        u8 *q = b + 4;
        memcpy(&m->x0, q, 4); memcpy(&m->z0, q + 4, 4); memcpy(&m->cell, q + 8, 4);
        m->nx = *(u32 *)(q + 12); m->nz = *(u32 *)(q + 16); m->ntri = *(u32 *)(q + 20); q += 24;
        m->tri = malloc(m->ntri * 48); memcpy(m->tri, q, m->ntri * 48); q += m->ntri * 48;
        u32 nl = *(u32 *)q; q += 4;
        m->cells = malloc(m->nx * m->nz * 8); memcpy(m->cells, q, m->nx * m->nz * 8); q += m->nx * m->nz * 8;
        m->list = malloc(nl * 4 + 4); memcpy(m->list, q, nl * 4);
        m->stamp = calloc(m->ntri + 1, 4);
    }
    free(b);
    if (nmaps < 8) maps[nmaps++] = m;
    return m;
}

void world_load(const char *name) { cur = map_get(name); }
void world_preload(const char *name) { map_get(name); }

static Map *last_drawn;
// pass 0: opaque surfaces; pass 1: translucent glass (hide_entrance skips the smashable entrance panes)
static int draw_pass(Map *m, int pass, bool hide_entrance, int maxlayer, float cx, float cz, float radius) {
    int drawn = 0;
    for (int c = 0; c < m->nchunk; c++) {
        Chunk *ch = &m->chunks[c];
        if (ch->layer > maxlayer) continue;
        float nx = fmaxf(ch->bmin[0], fminf(cx, ch->bmax[0])), nz = fmaxf(ch->bmin[2], fminf(cz, ch->bmax[2]));
        if ((nx - cx) * (nx - cx) + (nz - cz) * (nz - cz) > radius * radius) continue;
        V3 ctr = {(ch->bmin[0] + ch->bmax[0]) * 0.5f, (ch->bmin[1] + ch->bmax[1]) * 0.5f, (ch->bmin[2] + ch->bmax[2]) * 0.5f};
        float dx = ch->bmax[0] - ch->bmin[0], dy = ch->bmax[1] - ch->bmin[1], dz = ch->bmax[2] - ch->bmin[2];
        if (!eng_visible(ctr, 0.5f * sqrtf(dx * dx + dy * dy + dz * dz))) continue;
        for (int s = 0; s < ch->nsub; s++) {
            Sub *sb = &ch->subs[s];
            if ((sb->flags & 1) != pass) continue;
            if (pass && hide_entrance && (sb->flags & 2)) continue;
            eng_draw_batch(sb->tex < m->ntex ? m->tex[sb->tex] : NULL, sb->vbo, sb->ibo, sb->nidx);
            drawn += sb->nidx / 3;
        }
    }
    return drawn;
}
int world_draw(const char *name, int maxlayer, float cx, float cz, float radius) {
    Map *m = map_get(name);
    last_drawn = m;
    return draw_pass(m, 0, false, maxlayer, cx, cz, radius);
}
int world_draw_glass(const char *name, int maxlayer, float cx, float cz, float radius, bool hide_entrance) {
    Map *m = map_get(name);
    eng_glass_begin();
    int n = draw_pass(m, 1, hide_entrance, maxlayer, cx, cz, radius);
    eng_glass_end();
    return n;
}
// nearest baked light of the map drawn last (street lamps); out = x y z r g b radius
bool world_nearest_light(float x, float y, float z, float *out) {
    Map *m = last_drawn;
    if (!m || !m->nlight) return false;
    float best = 1e9f; int bi = -1;
    for (int i = 0; i < m->nlight; i++) {
        float *L = m->lights + i * 7;
        float d = (L[0] - x) * (L[0] - x) + (L[2] - z) * (L[2] - z);
        if (d < best) { best = d; bi = i; }
    }
    float *L = m->lights + bi * 7;
    if (best > L[6] * L[6]) return false;
    memcpy(out, L, 28);
    (void)y;
    return true;
}

// ---------------------------------------------------------------- geometry helpers
static inline float dot3(const float *a, const float *b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }

static bool ray_tri(const float *t, const float o[3], const float d[3], float *dist) {
    const float *v0 = t, *v1 = t + 3, *v2 = t + 6;
    float e1[3] = {v1[0] - v0[0], v1[1] - v0[1], v1[2] - v0[2]}, e2[3] = {v2[0] - v0[0], v2[1] - v0[1], v2[2] - v0[2]};
    float p[3] = {d[1] * e2[2] - d[2] * e2[1], d[2] * e2[0] - d[0] * e2[2], d[0] * e2[1] - d[1] * e2[0]};
    float det = dot3(e1, p);
    if (fabsf(det) < 1e-7f) return false;
    float inv = 1.f / det;
    float s[3] = {o[0] - v0[0], o[1] - v0[1], o[2] - v0[2]};
    float u = dot3(s, p) * inv; if (u < 0 || u > 1) return false;
    float q[3] = {s[1] * e1[2] - s[2] * e1[1], s[2] * e1[0] - s[0] * e1[2], s[0] * e1[1] - s[1] * e1[0]};
    float v = dot3(d, q) * inv; if (v < 0 || u + v > 1) return false;
    float tt = dot3(e2, q) * inv;
    if (tt < 0) return false;
    *dist = tt; return true;
}

static void closest_on_tri(const float *t, const float p[3], float out[3]) {
    const float *a = t, *b = t + 3, *c = t + 6;
    float ab[3] = {b[0] - a[0], b[1] - a[1], b[2] - a[2]}, ac[3] = {c[0] - a[0], c[1] - a[1], c[2] - a[2]}, ap[3] = {p[0] - a[0], p[1] - a[1], p[2] - a[2]};
    float d1 = dot3(ab, ap), d2 = dot3(ac, ap);
    if (d1 <= 0 && d2 <= 0) { memcpy(out, a, 12); return; }
    float bp[3] = {p[0] - b[0], p[1] - b[1], p[2] - b[2]};
    float d3 = dot3(ab, bp), d4 = dot3(ac, bp);
    if (d3 >= 0 && d4 <= d3) { memcpy(out, b, 12); return; }
    float vc = d1 * d4 - d3 * d2;
    if (vc <= 0 && d1 >= 0 && d3 <= 0) { float v = d1 / (d1 - d3); for (int k = 0; k < 3; k++) out[k] = a[k] + v * ab[k]; return; }
    float cp[3] = {p[0] - c[0], p[1] - c[1], p[2] - c[2]};
    float d5 = dot3(ab, cp), d6 = dot3(ac, cp);
    if (d6 >= 0 && d5 <= d6) { memcpy(out, c, 12); return; }
    float vb = d5 * d2 - d1 * d6;
    if (vb <= 0 && d2 >= 0 && d6 <= 0) { float w = d2 / (d2 - d6); for (int k = 0; k < 3; k++) out[k] = a[k] + w * ac[k]; return; }
    float va = d3 * d6 - d5 * d4;
    if (va <= 0 && (d4 - d3) >= 0 && (d5 - d6) >= 0) { float w = (d4 - d3) / ((d4 - d3) + (d5 - d6)); for (int k = 0; k < 3; k++) out[k] = b[k] + w * (c[k] - b[k]); return; }
    float den = 1.f / (va + vb + vc), v = vb * den, w = vc * den;
    for (int k = 0; k < 3; k++) out[k] = a[k] + ab[k] * v + ac[k] * w;
}

#define FOR_CELLS(m, xa, za, xb, zb) \
    int ca0 = (int)floorf(((xa) - m->x0) / m->cell), ca1 = (int)floorf(((xb) - m->x0) / m->cell); \
    int cb0 = (int)floorf(((za) - m->z0) / m->cell), cb1 = (int)floorf(((zb) - m->z0) / m->cell); \
    if (ca0 < 0) ca0 = 0; if (cb0 < 0) cb0 = 0; if (ca1 >= m->nx) ca1 = m->nx - 1; if (cb1 >= m->nz) cb1 = m->nz - 1; \
    m->stampv++; \
    for (int cb = cb0; cb <= cb1; cb++) for (int ca = ca0; ca <= ca1; ca++) { \
        u32 off = m->cells[(cb * m->nx + ca) * 2], cnt = m->cells[(cb * m->nx + ca) * 2 + 1]; \
        for (u32 li = 0; li < cnt; li++) { u32 ti = m->list[off + li]; if (m->stamp[ti] == m->stampv) continue; m->stamp[ti] = m->stampv; \
            const float *T = m->tri + ti * 12;
#define END_CELLS }}

// highest floor under (x,z) between y-down and y+up
static bool floor_at(Map *m, float x, float y, float z, float up, float down, float *fy) {
    float o[3] = {x, y + up, z}, d[3] = {0, -1, 0};
    float best = 1e9f; bool hit = false;
    FOR_CELLS(m, x - 0.01f, z - 0.01f, x + 0.01f, z + 0.01f)
        if (T[10] < 0.3f) continue;
        float dist;
        if (ray_tri(T, o, d, &dist) && dist < up + down && dist < best) { best = dist; hit = true; }
    END_CELLS
    if (hit) *fy = o[1] - best;
    return hit;
}

CollideResult world_collide(float x, float y, float z, float dx, float dy, float dz, float r, float h) {
    CollideResult R = {x + dx, y + dy, z + dz, false, false, false};
    Map *m = cur;
    if (!m || !m->tri) return R;
    float nx = x + dx, nz = z + dz, ny = y;
    const float step = 0.45f;
    // horizontal: push the cylinder out of walls (sample two heights), three passes
    for (int pass = 0; pass < 3; pass++) {
        bool any = false;
        FOR_CELLS(m, nx - r - 0.1f, nz - r - 0.1f, nx + r + 0.1f, nz + r + 0.1f)
            if (fabsf(T[10]) > 0.75f) continue;            // floors/ceilings handled vertically
            float tmin = fminf(T[1], fminf(T[4], T[7])), tmax = fmaxf(T[1], fmaxf(T[4], T[7]));
            if (tmax < ny + step || tmin > ny + h) continue;
            for (int s = 0; s < 2; s++) {
                float sy = ny + step + (h - step) * (s ? 0.85f : 0.15f);
                if (sy < tmin - 0.05f || sy > tmax + 0.05f) continue;
                float p[3] = {nx, sy, nz}, c[3];
                closest_on_tri(T, p, c);
                float ex = nx - c[0], ez = nz - c[2], ey = sy - c[1];
                float d2 = ex * ex + ez * ez;
                if (d2 < r * r && fabsf(ey) < 0.3f) {
                    float d = sqrtf(d2);
                    if (d < 1e-4f) { ex = T[9]; ez = T[11]; d = sqrtf(ex * ex + ez * ez) + 1e-6f; nx += ex / d * r; nz += ez / d * r; }
                    else { nx += ex / d * (r - d); nz += ez / d * (r - d); }
                    any = true; R.wall = true;
                    break;
                }
            }
        END_CELLS
        if (!any) break;
    }
    // vertical
    ny = y + dy;
    float fy;
    if (floor_at(m, nx, y, nz, step, (dy < 0 ? -dy : 0) + 0.6f, &fy)) {
        if (ny <= fy + 0.001f) { ny = fy; R.ground = true; }
        else if (dy <= 0 && ny - fy < 0.06f) { ny = fy; R.ground = true; }   // stick to slopes/stairs going down
    }
    if (dy > 0) {
        float o[3] = {nx, y + 0.2f, nz}, d[3] = {0, 1, 0}, best = 1e9f; bool hit = false;
        FOR_CELLS(m, nx - 0.01f, nz - 0.01f, nx + 0.01f, nz + 0.01f)
            if (T[10] > -0.3f) continue;
            float dist; if (ray_tri(T, o, d, &dist) && dist < best) { best = dist; hit = true; }
        END_CELLS
        if (hit && o[1] + best < ny + h) { ny = o[1] + best - h; R.ceil = true; if (ny < y) ny = y; }
    }
    R.x = nx; R.y = ny; R.z = nz;
    return R;
}

bool world_raycast(float x, float y, float z, float dx, float dy, float dz, float maxd, float *hx, float *hy, float *hz, float *hd) {
    Map *m = cur;
    if (!m || !m->tri) return false;
    float l = sqrtf(dx * dx + dy * dy + dz * dz); if (l < 1e-6f) return false;
    float d[3] = {dx / l, dy / l, dz / l}, o[3] = {x, y, z};
    float ex = x + d[0] * maxd, ez = z + d[2] * maxd;
    float best = maxd; bool hit = false; (void)hit;
    // walk the grid in steps along the ray (cells are small; this keeps it simple)
    float stepl = m->cell * 0.9f;
    int nsteps = (int)(maxd / stepl) + 1;
    m->stampv++;
    u32 sv = m->stampv;
    for (int i = 0; i <= nsteps; i++) {
        float t0 = i * stepl, px = x + d[0] * t0, pz = z + d[2] * t0;
        int ca = (int)floorf((px - m->x0) / m->cell), cb = (int)floorf((pz - m->z0) / m->cell);
        for (int ob = -1; ob <= 1; ob++) for (int oa = -1; oa <= 1; oa++) {
            int a = ca + oa, b = cb + ob;
            if (a < 0 || b < 0 || a >= m->nx || b >= m->nz) continue;
            u32 off = m->cells[(b * m->nx + a) * 2], cnt = m->cells[(b * m->nx + a) * 2 + 1];
            for (u32 li = 0; li < cnt; li++) {
                u32 ti = m->list[off + li];
                if (m->stamp[ti] == sv) continue;
                m->stamp[ti] = sv;
                float dist;
                if (ray_tri(m->tri + ti * 12, o, d, &dist) && dist < best) { best = dist; hit = true; }
            }
        }
        if (best <= t0) break;          // nearest hit is behind the cells still to come
    }
    (void)ex; (void)ez;
    if (best < maxd) {
        *hd = best; *hx = x + d[0] * best; *hy = y + d[1] * best; *hz = z + d[2] * best;
        return true;
    }
    return false;
}
