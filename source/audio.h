#pragma once
void audio_init(void);
void audio_exit(void);
void audio_update(void);
void audio_preload(const char *name);
void sfx_play(const char *name);
void sfx_volume(float v);
void music_loop(const char *name);
void music_volume(float v);
