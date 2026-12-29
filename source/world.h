#pragma once
#include <stdbool.h>
typedef struct { float x, y, z; bool ground, wall, ceil; } CollideResult;
void world_load(const char *name);
void world_preload(const char *name);
int  world_draw(const char *name, int maxlayer, float cx, float cz, float radius);
CollideResult world_collide(float x, float y, float z, float dx, float dy, float dz, float r, float h);
bool world_raycast(float x, float y, float z, float dx, float dy, float dz, float maxd, float *hx, float *hy, float *hz, float *hd);
int  world_draw_glass(const char *name, int maxlayer, float cx, float cz, float radius, bool hide_entrance);
bool world_nearest_light(float x, float y, float z, float *out);
