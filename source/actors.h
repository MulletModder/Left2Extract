#pragma once
#include "engine.h"
enum { POSE_IDLE, POSE_RUN, POSE_SHOVE, POSE_HEAL, POSE_ZWALK, POSE_ZSWING, POSE_CROUCH, POSE_POUNCE, POSE_SCREAM, POSE_SLAM, POSE_CLIMB };
enum { CH_CARRIER, CH_SHAMBLER_A, CH_SHAMBLER_B, CH_LEAPER, CH_BLOATER, CH_SCREAMER, CH_JUGGERNAUT };
int draw_char(int kind, float x, float y, float z, float yaw, float pitch, int pose, float phase, int weapon, float swing, float scale);
int draw_weapon(int w, float x, float y, float z, float yaw, float pitch, float scale);
extern V3 last_muzzle;
Model *model_get(const char *name);
V3 char_muzzle(int weapon, float x, float y, float z, float yaw);
