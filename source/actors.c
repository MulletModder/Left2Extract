// Left2Extract native: procedural poses for the rigid-part characters, weapons held in the hand
#include "engine.h"
#include "actors.h"
V3 last_muzzle;
#include <math.h>
#include <string.h>
#include <stdio.h>

static const char *CHAR_MDL[] = {"ps1_carrier", "ps1_shambler_a", "ps1_shambler_b", "ps1_leaper", "ps1_bloater", "ps1_screamer", "ps1_juggernaut"};
static const char *WPN_MDL[] = {"ps1_gun_carbine", "ps1_gun_shotgun", "ps1_gun_smg", "ps1_gun_pistol", "ps1_gun_revolver",
                                "ps1_melee_pan", "ps1_melee_knuckles", "ps1_melee_katana", "ps1_melee_axe"};
enum { P_PELVIS, P_TORSO, P_HEAD, P_UAR, P_FAR, P_HR, P_UAL, P_FAL, P_HL, P_THR, P_SHR, P_FTR, P_THL, P_SHL, P_FTL, NP };
static const char *PNAMES[NP] = {"pelvis", "torso", "head", "upperarm_R", "forearm_R", "hand_R", "upperarm_L", "forearm_L", "hand_L",
                                 "thigh_R", "shin_R", "foot_R", "thigh_L", "shin_L", "foot_L"};
typedef struct { Model *m; int idx[NP]; } CharDef;
static CharDef chars[8];
static Model *wpn[9];

Model *model_get(const char *name);

static CharDef *char_get(int k) {
    if (k < 0 || k > 6) k = 1;
    CharDef *c = &chars[k];
    if (!c->m) {
        c->m = model_get(CHAR_MDL[k]);
        for (int i = 0; i < NP; i++) c->idx[i] = c->m ? mdl_part(c->m, PNAMES[i]) : -1;
    }
    return c;
}

#define D2R 0.017453293f
static PartPose pose[MAX_PARTS];
static void set(CharDef *c, int p, float rx, float ry, float rz) {
    int i = c->idx[p]; if (i < 0) return;
    pose[i].rx += rx; pose[i].ry += ry; pose[i].rz += rz;
}

// ---------------------------------------------------------------- two-handed gun hold (2-bone IK)
// all in the character's root frame (+Z forward, right hand at -X). g = grip, rw/lw = wrist targets,
// t = torso yaw (blades the shoulders), mz = muzzle (y, z) in gun space
typedef struct { float g[3], rw[3], lw[3], t, mz[2]; } GunHold;
static const GunHold HOLD[5] = {
    {{-0.10f, 1.31f, 0.22f}, {-0.10f, 1.38f, 0.18f}, {-0.09f, 1.36f, 0.52f}, -0.50f, {0.035f, 0.90f}},   // carbine
    {{-0.10f, 1.31f, 0.30f}, {-0.10f, 1.38f, 0.26f}, {-0.09f, 1.35f, 0.56f}, -0.50f, {0.030f, 0.79f}},   // shotgun
    {{-0.10f, 1.30f, 0.26f}, {-0.10f, 1.37f, 0.22f}, {-0.08f, 1.34f, 0.44f}, -0.45f, {0.030f, 0.51f}},   // smg
    {{-0.06f, 1.32f, 0.44f}, {-0.06f, 1.38f, 0.41f}, {-0.02f, 1.34f, 0.40f}, -0.20f, {0.030f, 0.165f}},  // pistol
    {{-0.06f, 1.32f, 0.40f}, {-0.06f, 1.38f, 0.37f}, {-0.02f, 1.34f, 0.36f}, -0.20f, {0.040f, 0.31f}},   // revolver
};
static float len3(const float *v) { return sqrtf(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]); }
static void roty(float *v, float a) { float s = sinf(a), c = cosf(a), x = v[0] * c + v[2] * s, z = -v[0] * s + v[2] * c; v[0] = x; v[2] = z; }
static void rotx(float *v, float a) { float s = sinf(a), c = cosf(a), y = v[1] * c - v[2] * s, z = v[1] * s + v[2] * c; v[1] = y; v[2] = z; }
// Euler (ry, rx) turning the rest bone direction -Y onto d
static void aim_bone(const float *d, float *ry, float *rx) {
    float dy = -d[1]; if (dy > 1) dy = 1; if (dy < -1) dy = -1;
    *rx = -acosf(dy);
    float k = sinf(-*rx);
    *ry = k > 1e-4f ? atan2f(d[0], d[2]) : 0;
}
static void arm_ik(CharDef *c, int pu, int pf, int ph, const float *S, const float *T, float side, float tyaw) {
    const Model *m = c->m;
    int iu = c->idx[pu], iF = c->idx[pf], ih = c->idx[ph];
    if (iu < 0 || iF < 0 || ih < 0) return;
    float A = len3(m->parts[iF].joint), B = len3(m->parts[ih].joint);
    float v[3] = {T[0] - S[0], T[1] - S[1], T[2] - S[2]}, d = len3(v);
    float u[3] = {v[0] / d, v[1] / d, v[2] / d};
    if (d > A + B - 0.002f) d = A + B - 0.002f;
    if (d < fabsf(A - B) + 0.01f) d = fabsf(A - B) + 0.01f;
    float ca = (A * A + d * d - B * B) / (2 * A * d); if (ca > 1) ca = 1; if (ca < -1) ca = -1;
    float sa = sqrtf(1 - ca * ca);
    float pole[3] = {side * 0.7f, -1.0f, -0.3f}, pu_ = pole[0] * u[0] + pole[1] * u[1] + pole[2] * u[2];
    float p[3] = {pole[0] - u[0] * pu_, pole[1] - u[1] * pu_, pole[2] - u[2] * pu_}, pl = len3(p);
    for (int i = 0; i < 3; i++) p[i] /= pl;
    float E[3], W[3], d1[3], d2[3];
    for (int i = 0; i < 3; i++) { E[i] = S[i] + u[i] * A * ca + p[i] * A * sa; W[i] = S[i] + u[i] * d; }
    for (int i = 0; i < 3; i++) { d1[i] = (E[i] - S[i]) / A; d2[i] = (W[i] - E[i]) / B; }
    // into the (yawed) torso frame
    roty(d1, -tyaw); roty(d2, -tyaw);
    float ry1, rx1, ry2, rx2;
    aim_bone(d1, &ry1, &rx1);
    // forearm direction relative to the upper arm: R_u^T * d2 = Rx(-rx) Ry(-ry) d2
    roty(d2, -ry1); rotx(d2, -rx1);
    aim_bone(d2, &ry2, &rx2);
    pose[iu] = (PartPose){rx1, ry1, 0};
    pose[iF] = (PartPose){rx2, ry2, 0};
    pose[ih] = (PartPose){0.35f, 0, 0};
}
static float shove_k;
static void torso_pivot(CharDef *c, float *P) {
    const Model *m = c->m; int ip = c->idx[P_PELVIS], it = c->idx[P_TORSO];
    P[0] = P[1] = P[2] = 0;
    if (ip < 0 || it < 0) return;
    for (int i = 0; i < 3; i++) P[i] = m->parts[ip].joint[i] + m->parts[it].joint[i];
}
// tw: extra torso twist (shoulder check), push: how far the torso drives forward
static void hold_gun(CharDef *c, int w, float tw, float push) {
    const GunHold *h = &HOLD[w];
    const Model *m = c->m;
    int ip = c->idx[P_PELVIS], it = c->idx[P_TORSO];
    if (ip < 0 || it < 0) return;
    float ty = h->t + tw;
    pose[it] = (PartPose){0.06f * shove_k, ty, -0.09f * shove_k};   // the left shoulder dips into the check
    pose[ip] = (PartPose){0, 0, 0};
    float P[3]; torso_pivot(c, P);
    // wrist targets ride along with the twisted, pushed upper body
    float rw[3] = {h->rw[0] - P[0], h->rw[1] - P[1], h->rw[2] - P[2]}, lw[3] = {h->lw[0] - P[0], h->lw[1] - P[1], h->lw[2] - P[2]};
    roty(rw, tw); roty(lw, tw);
    for (int i = 0; i < 3; i++) { rw[i] += P[i]; lw[i] += P[i]; }
    rw[2] += push; lw[2] += push;
    float Pp[3] = {P[0], P[1], P[2] + push};
    for (int side = 0; side < 2; side++) {
        int iu = c->idx[side ? P_UAL : P_UAR]; if (iu < 0) continue;
        float j[3] = {m->parts[iu].joint[0], m->parts[iu].joint[1], m->parts[iu].joint[2]};
        roty(j, ty);
        float S[3] = {Pp[0] + j[0], Pp[1] + j[1], Pp[2] + j[2]};
        if (side == 0) arm_ik(c, P_UAR, P_FAR, P_HR, S, rw, -1, ty);
        else arm_ik(c, P_UAL, P_FAL, P_HL, S, lw, 1, ty);
    }
}

int draw_char(int kind, float x, float y, float z, float yaw, float pitch, int ps, float phase, int weapon, float swing, float scale) {
    CharDef *c = char_get(kind);
    if (!c->m) return 0;
    V3 ctr; float rad = mdl_radius(c->m, &ctr) * scale;
    if (!eng_visible((V3){x, y + 1.0f * scale, z}, rad + 0.6f)) return 0;
    memset(pose, 0, sizeof pose);
    float s = sinf(phase), co = cosf(phase);
    float ylift = 0;
    bool armed = weapon >= 0 && weapon <= 8;
    bool melee = weapon >= 5;
    switch (ps) {
    case POSE_RUN:
        set(c, P_THL, -0.65f * s, 0, 0); set(c, P_THR, 0.65f * s, 0, 0);
        set(c, P_SHL, 0.25f + 0.55f * fmaxf(0, -s), 0, 0); set(c, P_SHR, 0.25f + 0.55f * fmaxf(0, s), 0, 0);
        set(c, P_TORSO, 0.16f, 0, 0); set(c, P_HEAD, -0.1f, 0, 0);
        if (!armed) { set(c, P_UAL, 0.55f * s, 0, 0); set(c, P_UAR, -0.55f * s, 0, 0); set(c, P_FAL, -0.6f, 0, 0); set(c, P_FAR, -0.6f, 0, 0); }
        ylift = fabsf(co) * 0.04f;
        break;
    case POSE_SHOVE: {
        // light shoulder check: phase 0..1 over the shove, k peaks mid-way
        float k = sinf(fminf(fmaxf(phase, 0), 1) * 3.14159f);
        shove_k = k;
        if (!armed || melee) {
            set(c, P_TORSO, 0.12f * k, -0.5f * k, 0);
            set(c, P_UAL, -0.5f * k, -0.3f * k, 0.25f * k); set(c, P_FAL, -1.2f * k, 0, 0);
            set(c, P_UAR, -0.3f * k, 0.2f, 0); set(c, P_FAR, -0.9f, 0, 0);
        }
        set(c, P_THL, -0.45f * k, 0, 0); set(c, P_SHL, 0.35f * k, 0, 0);
        set(c, P_THR, 0.15f * k, 0, 0);
        ylift = -0.04f * k;
        break; }
    case POSE_HEAL:
        set(c, P_THL, -1.3f, 0, 0); set(c, P_SHL, 1.5f, 0, 0); set(c, P_FTL, -0.2f, 0, 0);
        set(c, P_THR, -0.2f, 0, 0); set(c, P_SHR, 1.6f, 0, 0);
        set(c, P_TORSO, 0.35f, 0, 0); set(c, P_UAR, -0.8f, 0.3f, 0); set(c, P_UAL, -0.9f, -0.3f, 0); set(c, P_FAR, -0.8f, 0, 0); set(c, P_FAL, -0.8f, 0, 0);
        ylift = -0.42f;
        break;
    case POSE_ZWALK:
        set(c, P_THL, -0.35f * s, 0, 0); set(c, P_THR, 0.35f * s, 0, 0);
        set(c, P_SHL, 0.15f + 0.3f * fmaxf(0, -s), 0, 0); set(c, P_SHR, 0.15f + 0.3f * fmaxf(0, s), 0, 0);
        set(c, P_UAR, -1.25f + 0.1f * s, 0.1f, 0); set(c, P_UAL, -1.1f - 0.1f * s, -0.1f, 0);
        set(c, P_FAR, -0.25f, 0, 0); set(c, P_FAL, -0.35f, 0, 0);
        set(c, P_TORSO, 0.25f, 0, 0.08f * s); set(c, P_HEAD, -0.15f, 0.25f, 0.2f);
        break;
    case POSE_ZSWING: {
        float k = sinf(phase * 2);
        set(c, P_UAR, -2.2f + 1.6f * k, 0.3f, 0); set(c, P_UAL, -1.0f - 0.5f * k, -0.2f, 0);
        set(c, P_TORSO, 0.3f, 0.3f * k, 0); set(c, P_HEAD, -0.2f, 0, 0);
        set(c, P_THL, -0.3f, 0, 0); set(c, P_SHL, 0.3f, 0, 0);
        break; }
    case POSE_CROUCH:
        set(c, P_TORSO, 0.75f, 0, 0); set(c, P_HEAD, -0.6f, 0, 0);
        set(c, P_THR, -1.2f, 0, 0); set(c, P_SHR, 1.9f, 0, 0); set(c, P_FTR, -0.6f, 0, 0);
        set(c, P_THL, -0.95f, 0, 0); set(c, P_SHL, 1.75f, 0, 0); set(c, P_FTL, -0.7f, 0, 0);
        set(c, P_UAR, -1.0f, 0.2f, 0); set(c, P_UAL, -0.8f, -0.2f, 0); set(c, P_FAR, -0.4f, 0, 0); set(c, P_FAL, -0.6f, 0, 0);
        ylift = -0.45f;
        break;
    case POSE_POUNCE:
        set(c, P_TORSO, 0.2f, 0, 0); set(c, P_HEAD, -0.5f, 0, 0);
        set(c, P_UAR, -2.6f, 0.15f, 0); set(c, P_UAL, -2.6f, -0.15f, 0);
        set(c, P_THR, 0.6f, 0, 0); set(c, P_SHR, 0.8f, 0, 0); set(c, P_THL, 0.4f, 0, 0); set(c, P_SHL, 1.0f, 0, 0);
        pitch += 55.f;
        break;
    case POSE_SCREAM:
        set(c, P_HEAD, -0.45f, 0, 0); set(c, P_TORSO, -0.12f, 0, 0);
        set(c, P_UAR, -0.3f, 0, -1.25f - 0.1f * s); set(c, P_UAL, -0.3f, 0, 1.25f + 0.1f * s);
        set(c, P_FAR, -0.3f, 0, 0); set(c, P_FAL, -0.3f, 0, 0);
        break;
    case POSE_SLAM:
        set(c, P_UAR, -2.9f + 1.8f * fmaxf(0, s), 0.2f, 0); set(c, P_UAL, -2.9f + 1.8f * fmaxf(0, s), -0.2f, 0);
        set(c, P_TORSO, -0.1f + 0.5f * fmaxf(0, s), 0, 0);
        set(c, P_THL, -0.3f, 0, 0); set(c, P_SHL, 0.3f, 0, 0);
        break;
    case POSE_CLIMB:
        set(c, P_UAR, -2.7f + 0.3f * s, 0, 0); set(c, P_UAL, -2.7f - 0.3f * s, 0, 0);
        set(c, P_THL, -1.0f - 0.4f * s, 0, 0); set(c, P_SHL, 1.2f, 0, 0); set(c, P_THR, -0.4f + 0.4f * s, 0, 0); set(c, P_SHR, 0.8f, 0, 0);
        break;
    default:   // idle: a slow breath
        set(c, P_TORSO, 0.02f + 0.015f * s, 0, 0);
        if (!armed) { set(c, P_UAR, 0.05f, 0, -0.08f); set(c, P_UAL, 0.05f, 0, 0.08f); set(c, P_FAR, -0.2f, 0, 0); set(c, P_FAL, -0.2f, 0, 0); }
        break;
    }
    shove_k = ps == POSE_SHOVE ? shove_k : 0;
    bool gun = armed && !melee && ps != POSE_HEAL;
    if (armed && melee && ps != POSE_HEAL && ps != POSE_SHOVE) {
        float sw = swing * D2R;
        set(c, P_TORSO, 0, sw, 0);
        set(c, P_UAR, -1.1f, 0.5f, 0); set(c, P_FAR, -0.9f, 0, 0);
        set(c, P_UAL, -0.5f, -0.4f, 0.1f); set(c, P_FAL, -0.8f, 0, 0);
    }
    if (gun) hold_gun(c, weapon, -0.38f * shove_k, 0);
    C3D_Mtx root; Mtx_Identity(&root);
    Mtx_Translate(&root, x, y + ylift * scale, z, true);
    Mtx_RotateY(&root, yaw * D2R, true); Mtx_RotateX(&root, pitch * D2R, true);
    Mtx_Translate(&root, 0.03f * shove_k, 0, 0.07f * shove_k, true);   // small left-shoulder check: a short lunge in
    Mtx_Scale(&root, scale, scale, scale);
    C3D_Mtx W[MAX_PARTS];
    int n = mdl_draw_mtx(c->m, &root, pose, 0, W);
    if (armed && c->idx[P_HR] >= 0 && ps != POSE_HEAL) {
        if (!wpn[weapon]) wpn[weapon] = model_get(WPN_MDL[weapon]);
        C3D_Mtx g;
        if (gun) {
            // rifles and pistols sit level in the root frame, pointing exactly where the shot goes
            // (during a shoulder check the whole hold turns with the torso and drives forward)
            const GunHold *h = &HOLD[weapon];
            float P[3]; torso_pivot(c, P);
            g = root;
            Mtx_Translate(&g, P[0], P[1], P[2], true);
            Mtx_RotateY(&g, -0.38f * shove_k, true);
            Mtx_Translate(&g, h->g[0] - P[0], h->g[1] - P[1], h->g[2] - P[2], true);
        } else {
            g = W[c->idx[P_HR]];
            Mtx_Translate(&g, 0, -0.08f, 0, true);
            Mtx_RotateX(&g, 1.5707963f, true);
            if (melee) Mtx_RotateX(&g, -1.1f, true);
        }
        n += mdl_draw_mtx(wpn[weapon], &g, NULL, 0, NULL);
        float mzz = melee ? 0.4f : HOLD[weapon].mz[1];
        C3D_FVec mz = Mtx_MultiplyFVec4(&g, FVec4_New(0, melee ? 0.04f : HOLD[weapon].mz[0], mzz, 1));
        last_muzzle = (V3){mz.x, mz.y, mz.z};
    }
    return n;
}

V3 char_muzzle(int w, float x, float y, float z, float yaw) {
    if (w < 0 || w > 4) w = 0;
    const GunHold *h = &HOLD[w];
    float mx = h->g[0], my = h->g[1] + h->mz[0], mzz = h->g[2] + h->mz[1];
    float s = sinf(yaw * D2R), co = cosf(yaw * D2R);
    return (V3){x + mx * co + mzz * s, y + my, z - mx * s + mzz * co};
}

int draw_weapon(int w, float x, float y, float z, float yaw, float pitch, float scale) {
    if (w < 0 || w > 8) return 0;
    if (!wpn[w]) wpn[w] = model_get(WPN_MDL[w]);
    return mdl_draw(wpn[w], (V3){x, y, z}, yaw * D2R, pitch * D2R, 0, scale, NULL);
}
