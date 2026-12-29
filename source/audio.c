// Left2Extract native: sound effects (preloaded) and streamed music via NDSP
#include <3ds.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "audio.h"

typedef struct { char name[24]; s16 *data; u32 nsamples; u32 rate; u8 ch; } Sound;
static Sound sounds[96]; static int nsounds;
static bool ndsp_ok;
static float sfx_vol = 0.9f, mus_vol = 0.5f;
static ndspWaveBuf sfx_buf[16];
static int next_ch = 1;

// music streaming
#define MUS_CH 0
#define MUS_BUFSZ (22050 * 2)       // samples per buffer (frames * channels)
static FILE *mus_f; static u32 mus_data_off, mus_data_len, mus_pos, mus_rate; static u8 mus_chn;
static s16 *mus_mem[2]; static ndspWaveBuf mus_wb[2];
static char mus_name[32];

static bool parse_wav(FILE *f, u32 *rate, u8 *ch, u32 *off, u32 *len) {
    u8 h[12]; if (fread(h, 1, 12, f) != 12 || memcmp(h, "RIFF", 4) || memcmp(h + 8, "WAVE", 4)) return false;
    bool fmt = false;
    while (1) {
        u8 c[8]; if (fread(c, 1, 8, f) != 8) return false;
        u32 sz = c[4] | c[5] << 8 | c[6] << 16 | c[7] << 24;
        if (!memcmp(c, "fmt ", 4)) {
            u8 b[16]; if (fread(b, 1, 16, f) != 16) return false;
            *ch = b[2]; *rate = b[4] | b[5] << 8 | b[6] << 16 | b[7] << 24;
            if ((b[14] | b[15] << 8) != 16) return false;
            fseek(f, sz - 16, SEEK_CUR); fmt = true;
        } else if (!memcmp(c, "data", 4)) {
            *off = ftell(f); *len = sz; return fmt;
        } else fseek(f, sz + (sz & 1), SEEK_CUR);
    }
}

void audio_init(void) {
    ndsp_ok = R_SUCCEEDED(ndspInit());
    if (!ndsp_ok) return;
    ndspSetOutputMode(NDSP_OUTPUT_STEREO);
    for (int i = 0; i < 24; i++) { ndspChnReset(i); }
}

void audio_exit(void) {
    if (mus_f) fclose(mus_f);
    if (ndsp_ok) ndspExit();
}

static Sound *get_sound(const char *name) {
    for (int i = 0; i < nsounds; i++) if (!strcmp(sounds[i].name, name)) return &sounds[i];
    if (nsounds >= 96) return NULL;
    char p[64]; snprintf(p, sizeof p, "romfs:/sfx/%s", name);
    FILE *f = fopen(p, "rb");
    Sound *s = &sounds[nsounds];
    memset(s, 0, sizeof *s); strncpy(s->name, name, 23);
    if (f) {
        u32 rate, off, len; u8 ch;
        if (parse_wav(f, &rate, &ch, &off, &len)) {
            s->data = linearAlloc(len); fseek(f, off, SEEK_SET);
            if (fread(s->data, 1, len, f) == len) { s->nsamples = len / 2 / ch; s->rate = rate; s->ch = ch; DSP_FlushDataCache(s->data, len); }
            else { linearFree(s->data); s->data = NULL; }
        }
        fclose(f);
    }
    nsounds++;
    return s;
}

void audio_preload(const char *name) { get_sound(name); }

void sfx_play(const char *name) {
    if (!ndsp_ok) return;
    Sound *s = get_sound(name);
    if (!s || !s->data) return;
    int ch = next_ch; next_ch = next_ch % 15 + 1;
    ndspChnWaveBufClear(ch);
    ndspChnSetInterp(ch, NDSP_INTERP_LINEAR);
    ndspChnSetRate(ch, s->rate);
    ndspChnSetFormat(ch, s->ch == 2 ? NDSP_FORMAT_STEREO_PCM16 : NDSP_FORMAT_MONO_PCM16);
    float mix[12] = {sfx_vol, sfx_vol};
    ndspChnSetMix(ch, mix);
    ndspWaveBuf *wb = &sfx_buf[ch];
    memset(wb, 0, sizeof *wb);
    wb->data_vaddr = s->data; wb->nsamples = s->nsamples; wb->looping = false;
    ndspChnWaveBufAdd(ch, wb);
}

void sfx_volume(float v) { sfx_vol = v; }

static void mus_fill(int i) {
    u32 want = MUS_BUFSZ * 2, got = 0;
    u8 *dst = (u8 *)mus_mem[i];
    while (got < want) {
        if (mus_pos >= mus_data_len) { mus_pos = 0; fseek(mus_f, mus_data_off, SEEK_SET); }
        u32 n = want - got; if (n > mus_data_len - mus_pos) n = mus_data_len - mus_pos;
        size_t r = fread(dst + got, 1, n, mus_f);
        if (r == 0) { mus_pos = mus_data_len; continue; }
        got += r; mus_pos += r;
    }
    DSP_FlushDataCache(mus_mem[i], want);
    mus_wb[i].data_vaddr = mus_mem[i];
    mus_wb[i].nsamples = want / 2 / mus_chn;
    ndspChnWaveBufAdd(MUS_CH, &mus_wb[i]);
}

void music_loop(const char *name) {
    if (!ndsp_ok) return;
    if (!strcmp(name, mus_name) && mus_f) return;
    strncpy(mus_name, name, 31);
    ndspChnWaveBufClear(MUS_CH);
    if (mus_f) fclose(mus_f);
    char p[64]; snprintf(p, sizeof p, "romfs:/music/%s", name);
    mus_f = fopen(p, "rb");
    if (!mus_f) return;
    if (!parse_wav(mus_f, &mus_rate, &mus_chn, &mus_data_off, &mus_data_len)) { fclose(mus_f); mus_f = NULL; return; }
    mus_pos = 0;
    if (!mus_mem[0]) { mus_mem[0] = linearAlloc(MUS_BUFSZ * 2); mus_mem[1] = linearAlloc(MUS_BUFSZ * 2); }
    ndspChnReset(MUS_CH);
    ndspChnSetInterp(MUS_CH, NDSP_INTERP_LINEAR);
    ndspChnSetRate(MUS_CH, mus_rate);
    ndspChnSetFormat(MUS_CH, mus_chn == 2 ? NDSP_FORMAT_STEREO_PCM16 : NDSP_FORMAT_MONO_PCM16);
    float mix[12] = {mus_vol, mus_vol};
    ndspChnSetMix(MUS_CH, mix);
    memset(mus_wb, 0, sizeof mus_wb);
    mus_fill(0); mus_fill(1);
}

void music_volume(float v) {
    mus_vol = v;
    if (!ndsp_ok) return;
    float mix[12] = {v, v};
    ndspChnSetMix(MUS_CH, mix);
}

void audio_update(void) {
    if (!ndsp_ok || !mus_f) return;
    for (int i = 0; i < 2; i++) if (mus_wb[i].status == NDSP_WBUF_DONE) mus_fill(i);
}
