// Left2Extract native engine
#pragma once
#include <3ds.h>
#include <citro3d.h>
#include <stdbool.h>
#include <stdint.h>

#define MAX_PARTS 24
typedef struct { float x, y, z; } V3;

typedef struct {
    char name[24];
    int parent;
    int nverts, nidx;
    float joint[3];
    float bmin[3], bmax[3];
    void *vbo;              // linear memory: pos3 uv2 nrm3
    u16 *ibo;
} Part;

typedef struct {
    int nparts;
    Part parts[MAX_PARTS];
    C3D_Tex *tex;
    float rmin[3], rmax[3]; // model-space bounds of everything
} Model;

typedef struct { float rx, ry, rz; } PartPose;     // local euler (radians) per part

// renderer
void eng_init(void);
void eng_exit(void);
void eng_frame_begin(void);
void eng_frame_end(void);
void eng_target_top(u32 clear_color);
void eng_target_bottom(u32 clear_color);
void eng_camera(V3 eye, V3 at, float fov_deg, float znear, float zfar);
void eng_fog(u32 color, float start, float end);
void eng_light(V3 dir, float amb, float diff);
void eng_snap(bool on);

C3D_Tex *tex_load(const char *path);
Model *mdl_load(const char *path);
void mdl_free(Model *m);
int  mdl_part(const Model *m, const char *name);
// draw a model; pose may be NULL. yaw/pitch in radians, scale uniform. Returns triangles drawn.
int  mdl_draw(const Model *m, V3 pos, float yaw, float pitch, float roll, float scale, const PartPose *pose);
// cull test against the current camera frustum (sphere)
bool eng_visible(V3 c, float r);

// 2D (screen-space) drawing for HUD: pixel coords, top screen 400x240 / bottom 320x240
void d2_begin(int w, int h);
void d2_rect(float x, float y, float w, float h, u32 rgba);
void d2_tex(C3D_Tex *t, float x, float y, float w, float h, float u0, float v0, float u1, float v1, u32 rgba);
void d2_text(const char *s, float x, float y, float scale, u32 rgba);
float d2_text_w(const char *s, float scale);
void d2_flush(void);

extern int eng_tris;
extern bool eng_mode3d;
void eng_bind3d(void);
void eng_fog_off(void);
bool eng_world_to_screen(V3 p, float *sx, float *sy);
int  mdl_draw_mtx(const Model *m, const C3D_Mtx *root, const PartPose *pose, u32 skipmask, C3D_Mtx *outw);
float mdl_radius(const Model *m, V3 *ctr);
void eng_draw_batch(C3D_Tex *t, void *vbo, u16 *ibo, int nidx);
void eng_quad3d(C3D_Tex *t, const V3 p[4], float u0, float v0, float u1, float v1, bool additive);
V3 eng_cam_right(void); V3 eng_cam_up(void); V3 eng_cam_eye(void);
void d2_clip(float x, float y, float w, float h);
void d2_clip_reset(void);
void d2_tri(float x0, float y0, float x1, float y1, float x2, float y2, u32 c);
void d2_line(float x0, float y0, float x1, float y1, u32 c);
void eng_light_rgb(V3 d, const float amb[3], const float diff[3]);
void eng_flash(V3 p, float r, float g, float b, float rad);
void eng_flash_off(void);
void eng_glass_begin(void);
void eng_glass_end(void);
