// Left2Extract native: co-op transport. Small unreliable datagrams between a host (peer 1) and guests:
//   kind 1  local wireless (UDS)          - 3DS to 3DS, no router
//   kind 2  UDP over Wi-Fi                - same network, a direct address, or a relay with a room code
// Everything above this (lobby, inputs, snapshots, resends) lives in scripts/coop.lua.
#include "net.h"
#include "lua/lauxlib.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <stdint.h>
#include <ctype.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <netdb.h>
#ifdef __3DS__
#include <3ds.h>
#include <malloc.h>
#include <sys/stat.h>
#define SERVER_PATH "sdmc:/3ds/Left2Extract/server.txt"
static uint64_t now_ms(void) { return osGetTime(); }
#define getpid_() (svcGetSystemTick() & 0xFFFF)
#else
#include <time.h>
#define getpid_() getpid()
#define SERVER_PATH "l2e_server.txt"
static uint64_t now_ms(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000ull + t.tv_nsec / 1000000; }
#endif

#define NET_PORT 24872
#define RELAY_PORT 24873            // tools/relay.py
#define NET_MAX 1400
#define RELAY_BASE 100              // peers that reach us through the relay
enum { ST_CLOSED, ST_OPEN, ST_LINKED, ST_JOINING, ST_ERROR };

static int kind, state; static bool hosting;
static char err[96], advert[64], room_code[8];
typedef struct { char info[64]; int idx; struct sockaddr_in a; uint64_t seen; } Room;
static Room rooms[8]; static int nrooms;
static void fail(const char *m) { snprintf(err, sizeof err, "%s", m); state = ST_ERROR; }

// ---------------------------------------------------------------- UDP
static int sock = -1;
static struct sockaddr_in host_addr, relay_addr; static bool relay_ok, via_relay;
typedef struct { struct sockaddr_in a; uint64_t seen; bool used; } Direct;
static Direct direct[8];
static uint8_t token[8]; static uint64_t relay_t; static char join_code[8];
#ifdef __3DS__
static u32 *soc_buf;
#endif

static bool same(const struct sockaddr_in *a, const struct sockaddr_in *b) { return a->sin_port == b->sin_port && a->sin_addr.s_addr == b->sin_addr.s_addr; }
static void raw_send(const struct sockaddr_in *a, const void *d, int n) { sendto(sock, d, n, 0, (const struct sockaddr *)a, sizeof *a); }

static bool resolve(const char *text, int port, struct sockaddr_in *out) {
    char h[80]; snprintf(h, sizeof h, "%s", text);
    char *c = strchr(h, ':');
    if (c) { *c = 0; port = atoi(c + 1); if (port < 1 || port > 65535) return false; }
    memset(out, 0, sizeof *out); out->sin_family = AF_INET; out->sin_port = htons(port);
    if (inet_aton(h, &out->sin_addr)) return true;
    struct hostent *e = gethostbyname(h);
    if (!e || !e->h_addr_list || !e->h_addr_list[0]) return false;
    memcpy(&out->sin_addr, e->h_addr_list[0], 4); return true;
}
static void server_get(char *b, size_t n) {
    b[0] = 0; FILE *f = fopen(SERVER_PATH, "r"); if (!f) return;
    if (!fgets(b, n, f)) b[0] = 0;
    fclose(f); b[strcspn(b, "\r\n \t")] = 0;
}
static void relay_say(char cmd) {
    uint8_t p[24]; int n = 5; memcpy(p, "L2R1", 4); p[4] = cmd;
    if (cmd == 'J') { memcpy(p + n, join_code, 4); n += 4; }
    if (cmd == 'J' || cmd == 'H') { memcpy(p + n, token, 8); n += 8; }
    raw_send(&relay_addr, p, n);
}

static bool udp_open(void) {
#ifdef __3DS__
    if (!soc_buf) soc_buf = memalign(0x1000, 0x80000);
    if (!soc_buf) { fail("NOT ENOUGH MEMORY FOR WI-FI"); return false; }
    if (R_FAILED(socInit(soc_buf, 0x80000))) { free(soc_buf); soc_buf = NULL; fail("WI-FI IS OFF OR NOT CONNECTED"); return false; }
    if (!gethostid()) { socExit(); free(soc_buf); soc_buf = NULL; fail("WI-FI IS OFF OR NOT CONNECTED"); return false; }
#endif
    sock = socket(AF_INET, SOCK_DGRAM, 0);
    if (sock < 0) { fail("COULD NOT OPEN A SOCKET"); return false; }
#ifndef __3DS__
    int one = 1; setsockopt(sock, SOL_SOCKET, SO_BROADCAST, &one, sizeof one);
#endif
    struct sockaddr_in a; memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_ANY);
    bool bound = false;
    for (int k = 0; k < 8 && !bound; k++) {         // the host's port is fixed, guests take any free one
        a.sin_port = htons(hosting ? NET_PORT : 49152 + (now_ms() * 7 + getpid_() * 31 + k * 977) % 16000);
        bound = bind(sock, (struct sockaddr *)&a, sizeof a) == 0;
    }
    if (!bound) { close(sock); sock = -1; fail("PORT 24872 IS BUSY"); return false; }
    fcntl(sock, F_SETFL, fcntl(sock, F_GETFL, 0) | O_NONBLOCK);
    uint64_t t = now_ms() * 2654435761u ^ (uintptr_t)&a;
#ifdef __3DS__
    t ^= svcGetSystemTick() * 0x9E3779B97F4A7C15ull;
#else
    t ^= (uint64_t)getpid() * 0x9E3779B97F4A7C15ull;
#endif
    memcpy(token, &t, 8);
    char s[80]; server_get(s, sizeof s);
    relay_ok = s[0] && resolve(s, RELAY_PORT, &relay_addr);
    if (hosting && relay_ok) { relay_say('H'); relay_t = now_ms(); }
    return true;
}
static void udp_close(void) {
    if (sock >= 0) { if (relay_ok && (via_relay || hosting)) relay_say('Q'); close(sock); sock = -1; }
#ifdef __3DS__
    if (soc_buf) { socExit(); free(soc_buf); soc_buf = NULL; }
#endif
    relay_ok = via_relay = false; memset(direct, 0, sizeof direct);
}
static void udp_scan(void) {
    struct sockaddr_in a; memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(NET_PORT);
    a.sin_addr.s_addr = htonl(INADDR_BROADCAST); raw_send(&a, "L2F1", 4);
#ifdef __3DS__
    struct in_addr ip, mask, bc;
    if (SOCU_GetIPInfo(&ip, &mask, &bc) == 0) { a.sin_addr = bc; raw_send(&a, "L2F1", 4); }
#else
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK); raw_send(&a, "L2F1", 4);
#endif
    for (int i = 0; i < nrooms;) if (now_ms() - rooms[i].seen > 5000) rooms[i] = rooms[--nrooms]; else i++;
}
static void udp_send(int peer, const char *d, int n) {
    static uint8_t p[NET_MAX + 8];
    bool rel = hosting ? peer >= RELAY_BASE : via_relay;
    if (rel) {
        memcpy(p, "L2R1D", 5); p[5] = hosting ? peer - RELAY_BASE : 1; memcpy(p + 6, d, n);
        raw_send(&relay_addr, p, n + 6); return;
    }
    memcpy(p, "L2D1", 4); memcpy(p + 4, d, n);
    if (!hosting) raw_send(&host_addr, p, n + 4);
    else if (peer >= 2 && peer < 10 && direct[peer - 2].used) raw_send(&direct[peer - 2].a, p, n + 4);
}
// returns the length and fills *peer, or -1 when nothing is waiting
static int udp_recv(int *peer, char *out) {
    static uint8_t p[2048];
    uint64_t t = now_ms();
    if (relay_ok && (hosting || via_relay) && t - relay_t > (state == ST_JOINING || (hosting && !room_code[0]) ? 700 : 5000)) {
        relay_t = t; relay_say(hosting ? 'H' : 'J');        // also keeps the router's port open
    }
    for (int guard = 0; guard < 64; guard++) {
        struct sockaddr_in a; socklen_t al = sizeof a;
        int n = recvfrom(sock, p, sizeof p, 0, (struct sockaddr *)&a, &al);
        if (n < 4) { if (n < 0) return -1; continue; }
        if (!memcmp(p, "L2R1", 4) && n >= 5) {
            if (!relay_ok || !same(&a, &relay_addr)) continue;
            if (p[4] == 'h' && n >= 9 && hosting) { memcpy(room_code, p + 5, 4); room_code[4] = 0; }
            else if (p[4] == 'j' && state == ST_JOINING) state = ST_LINKED;
            else if (p[4] == 'e' && !hosting && via_relay) { fail(n > 5 && p[5] == 2 ? "THAT ROOM IS FULL" : "NO ROOM WITH THAT CODE"); return -1; }
            else if (p[4] == 'D' && n > 6 && n - 6 <= NET_MAX) {
                if (hosting) *peer = RELAY_BASE + p[5]; else { if (!via_relay || p[5] != 1) continue; *peer = 1; }
                memcpy(out, p + 6, n - 6); return n - 6;
            }
        } else if (!memcmp(p, "L2F1", 4)) {
            if (hosting) { char r[80]; int k = snprintf(r, sizeof r, "L2A1%s", advert); raw_send(&a, r, k); }
        } else if (!memcmp(p, "L2A1", 4)) {
            if (hosting) continue;
            int i; for (i = 0; i < nrooms; i++) if (same(&rooms[i].a, &a)) break;
            if (i == nrooms) { if (nrooms >= 8) continue; nrooms++; }
            int k = n - 4; if (k > 63) k = 63;
            memcpy(rooms[i].info, p + 4, k); rooms[i].info[k] = 0; rooms[i].a = a; rooms[i].seen = t;
        } else if (!memcmp(p, "L2D1", 4) && n > 4 && n - 4 <= NET_MAX) {
            if (!hosting) { if (via_relay || state != ST_LINKED || !same(&a, &host_addr)) continue; *peer = 1; }
            else {
                int i, slot = -1;
                for (i = 0; i < 8; i++) {
                    if (direct[i].used && same(&direct[i].a, &a)) { slot = i; break; }
                    if (slot < 0 && (!direct[i].used || t - direct[i].seen > 30000)) slot = i;
                }
                if (slot < 0) continue;
                direct[slot].used = true; direct[slot].a = a; direct[slot].seen = t; *peer = slot + 2;
            }
            memcpy(out, p + 4, n - 4); return n - 4;
        }
    }
    return -1;
}
static bool udp_join(int i, const char *text) {
    if (text) {
        int n = strlen(text); bool code = n == 4;
        for (int k = 0; k < n && code; k++) code = isalnum((unsigned char)text[k]);
        if (code) {
            if (!relay_ok) { fail("SET THE ONLINE SERVER FIRST"); return false; }
            for (int k = 0; k < 4; k++) join_code[k] = toupper((unsigned char)text[k]);
            via_relay = true; state = ST_JOINING; relay_say('J'); relay_t = now_ms(); return true;
        }
        if (!resolve(text, NET_PORT, &host_addr)) { fail("CAN'T FIND THAT ADDRESS"); return false; }
    } else host_addr = rooms[i].a;
    via_relay = false; state = ST_LINKED; return true;
}

// ---------------------------------------------------------------- UDS (3DS only)
#ifdef __3DS__
#define UDS_ID 0x4C324538           // "L2E8"
#define UDS_CH 1
static const char PASS[] = "Left2Extract co-op";
static bool uds_up, uds_bound; static udsBindContext uds_bind;
static udsNetworkScanInfo *scan_res; static size_t scan_n;
static Thread scan_thr; static volatile bool scan_done;
static void scan_main(void *arg) {
    static u8 __attribute__((aligned(4))) buf[0x4000];
    udsNetworkScanInfo *r = NULL; size_t n = 0;
    if (R_FAILED(udsScanBeacons(buf, sizeof buf, &r, &n, UDS_ID, 0, NULL, false))) { r = NULL; n = 0; }
    scan_res = r; scan_n = n; __sync_synchronize(); scan_done = true;
}
static void scan_wait(void) { if (scan_thr) { threadJoin(scan_thr, U64_MAX); threadFree(scan_thr); scan_thr = NULL; } }
static udsNetworkScanInfo *found; static size_t nfound;
static void uds_collect(void) {
    if (!scan_thr || !scan_done) return;
    scan_wait(); free(found); found = scan_res; nfound = scan_n; scan_res = NULL; nrooms = 0;
    for (size_t i = 0; i < nfound && nrooms < 8; i++) {
        size_t got = 0; char b[64] = {0};
        if (R_FAILED(udsGetNetworkStructApplicationData(&found[i].network, b, 63, &got)) || got < 4 || memcmp(b, "L2E1", 4)) continue;
        b[63] = 0; snprintf(rooms[nrooms].info, sizeof rooms[0].info, "%s", b + 4); rooms[nrooms++].idx = i;
    }
}
static void uds_scan(void) {
    uds_collect(); if (scan_thr) return;
    scan_done = false; scan_thr = threadCreate(scan_main, NULL, 0x4000, 0x31, -2, false);
}
static void uds_advert(void) { char b[64]; memset(b, 0, sizeof b); snprintf(b, sizeof b, "L2E1%s", advert); udsSetApplicationData(b, 63); }
static bool uds_open(void) {
    if (R_FAILED(udsInit(0x3000, NULL))) { fail("LOCAL WIRELESS IS NOT AVAILABLE"); return false; }
    uds_up = true;
    if (!hosting) return true;
    udsNetworkStruct ns; udsGenerateDefaultNetworkStruct(&ns, UDS_ID, 0, 4);
    if (R_FAILED(udsCreateNetwork(&ns, PASS, sizeof PASS, &uds_bind, UDS_CH, UDS_DEFAULT_RECVBUFSIZE))) { fail("COULD NOT START LOCAL WIRELESS"); return false; }
    uds_bound = true; uds_advert(); return true;
}
static void uds_close(void) {
    scan_wait(); free(scan_res); scan_res = NULL; free(found); found = NULL; nfound = 0;
    if (uds_bound) { if (hosting) udsDestroyNetwork(); else udsDisconnectNetwork(); udsUnbind(&uds_bind); uds_bound = false; }
    if (uds_up) { udsExit(); uds_up = false; }
}
static bool uds_join(int i) {
    scan_wait(); free(scan_res); scan_res = NULL;      // rooms[] still points into found[]
    Result r = -1;
    for (int k = 0; k < 4 && R_FAILED(r); k++)
        r = udsConnectNetwork(&found[rooms[i].idx].network, PASS, sizeof PASS, &uds_bind, UDS_BROADCAST_NETWORKNODEID, UDSCONTYPE_Client, UDS_CH, UDS_DEFAULT_RECVBUFSIZE);
    if (R_FAILED(r)) { fail("COULD NOT JOIN THAT GAME"); return false; }
    uds_bound = true; state = ST_LINKED; return true;
}
static int uds_recv(int *peer, char *out) {
    if (!uds_bound) return -1;
    if (!hosting && udsWaitConnectionStatusEvent(false, false)) {
        udsConnectionStatus s;
        if (R_SUCCEEDED(udsGetConnectionStatus(&s)) && s.status == 3) { fail("LOST THE HOST"); return -1; }
    }
    static u8 __attribute__((aligned(4))) b[UDS_DATAFRAME_MAXSIZE + 2];
    size_t n = 0; u16 src = 0;
    if (R_FAILED(udsPullPacket(&uds_bind, b, UDS_DATAFRAME_MAXSIZE, &n, &src)) || !n || n > NET_MAX) return -1;
    if (!hosting && src != UDS_HOST_NETWORKNODEID) return 0;
    *peer = src; memcpy(out, b, n); return n;
}
#endif

// ---------------------------------------------------------------- Lua API
static void close_all(void) {
    if (kind == 2) udp_close();
#ifdef __3DS__
    if (kind == 1) uds_close();
    if (kind) aptSetSleepAllowed(true);
#endif
    kind = 0; state = ST_CLOSED; nrooms = 0; room_code[0] = 0;
}
// net_open(kind, host, advert) -> ok
static int l_open(lua_State *l) {
    close_all(); err[0] = 0;
    kind = luaL_checkinteger(l, 1); hosting = lua_toboolean(l, 2); snprintf(advert, sizeof advert - 4, "%s", luaL_optstring(l, 3, ""));
    state = hosting ? ST_LINKED : ST_OPEN;
    bool ok = false;
    if (kind == 2) ok = udp_open();
#ifdef __3DS__
    else if (kind == 1) ok = uds_open();
    aptSetSleepAllowed(false);              // closing the lid would drop everyone
#else
    else fail("LOCAL WIRELESS IS NOT AVAILABLE");
#endif
    if (!ok) { close_all(); state = ST_ERROR; }
    lua_pushboolean(l, ok); return 1;
}
static int l_close(lua_State *l) { close_all(); return 0; }
static int l_status(lua_State *l) { lua_pushinteger(l, state); lua_pushstring(l, err); return 2; }
static int l_code(lua_State *l) { lua_pushstring(l, room_code); return 1; }
static int l_advert(lua_State *l) {
    snprintf(advert, sizeof advert - 4, "%s", luaL_checkstring(l, 1));
#ifdef __3DS__
    if (kind == 1 && uds_bound && hosting) uds_advert();
#endif
    return 0;
}
static int l_scan(lua_State *l) {
    if (state != ST_OPEN) return 0;
    if (kind == 2) udp_scan();
#ifdef __3DS__
    if (kind == 1) uds_scan();
#endif
    return 0;
}
static int l_rooms(lua_State *l) {
    if (kind == 2 && state == ST_OPEN) { char b[NET_MAX]; int p; udp_recv(&p, b); }
#ifdef __3DS__
    if (kind == 1) uds_collect();
#endif
    lua_newtable(l);
    for (int i = 0; i < nrooms; i++) { lua_pushstring(l, rooms[i].info); lua_rawseti(l, -2, i + 1); }
    return 1;
}
// net_join(room number from net_rooms, or "CODE" / "address[:port]") -> ok
static int l_join(lua_State *l) {
    bool ok = false; int i = -1; const char *s = NULL;
    if (lua_type(l, 1) == LUA_TNUMBER) i = (int)lua_tointeger(l, 1) - 1; else s = luaL_checkstring(l, 1);
    if (state != ST_OPEN || (!s && (i < 0 || i >= nrooms))) { lua_pushboolean(l, 0); return 1; }
    if (kind == 2) ok = udp_join(i, s);
#ifdef __3DS__
    if (kind == 1 && !s) ok = uds_join(i);
#endif
    lua_pushboolean(l, ok); return 1;
}
static int l_send(lua_State *l) {
    int peer = luaL_checkinteger(l, 1); size_t n; const char *d = luaL_checklstring(l, 2, &n);
    if (state != ST_LINKED || n > NET_MAX || !n) return 0;
    if (kind == 2) udp_send(peer, d, n);
#ifdef __3DS__
    if (kind == 1 && uds_bound) udsSendTo(peer, UDS_CH, UDS_SENDFLAG_Default, d, n);
#endif
    return 0;
}
static int l_recv(lua_State *l) {
    static char b[NET_MAX + 8]; int peer = 0, n = -1;
    if (state != ST_LINKED && state != ST_JOINING) return 0;
    if (kind == 2) n = udp_recv(&peer, b);
#ifdef __3DS__
    if (kind == 1) do n = uds_recv(&peer, b); while (n == 0);
#endif
    if (n <= 0) return 0;
    lua_pushinteger(l, peer); lua_pushlstring(l, b, n); return 2;
}
static int l_address(lua_State *l) {
#ifdef __3DS__
    struct in_addr a; a.s_addr = kind == 2 ? gethostid() : 0; lua_pushstring(l, kind == 2 ? inet_ntoa(a) : "");
#else
    lua_pushstring(l, "127.0.0.1");
#endif
    return 1;
}
// net_server([new]) -> the relay address on the SD card
static int l_server(lua_State *l) {
    if (lua_isstring(l, 1)) {
#ifdef __3DS__
        mkdir("sdmc:/3ds", 0777); mkdir("sdmc:/3ds/Left2Extract", 0777);
#endif
        FILE *f = fopen(SERVER_PATH, "w"); if (f) { fprintf(f, "%s\n", lua_tostring(l, 1)); fclose(f); }
    }
    char s[80]; server_get(s, sizeof s); lua_pushstring(l, s); return 1;
}
static int l_name(lua_State *l) {
    char out[12] = "PLAYER";
#ifdef __3DS__
    if (R_SUCCEEDED(cfguInit())) {
        u16 w[0x1C / 2] = {0}; int n = 0;
        if (R_SUCCEEDED(CFGU_GetConfigInfoBlk2(0x1C, 0x000A0000, w)))
            for (int i = 0; i < 10 && w[i]; i++) if (w[i] > 32 && w[i] < 127) out[n++] = toupper((char)w[i]);
        if (n) out[n] = 0;
        cfguExit();
    }
#endif
    lua_pushstring(l, out); return 1;
}
// keyboard(hint, initial, max) -> text or nil
static int l_keyboard(lua_State *l) {
#ifdef __3DS__
    static char b[81]; SwkbdState k; int max = luaL_checkinteger(l, 3); if (max > 80) max = 80;
    swkbdInit(&k, SWKBD_TYPE_WESTERN, 2, max);
    swkbdSetHintText(&k, luaL_checkstring(l, 1)); swkbdSetInitialText(&k, luaL_checkstring(l, 2));
    if (swkbdInputText(&k, b, sizeof b) == SWKBD_BUTTON_RIGHT) { lua_pushstring(l, b); return 1; }
#endif
    return 0;
}
static const luaL_Reg NET[] = {
    {"net_open", l_open}, {"net_close", l_close}, {"net_status", l_status}, {"net_code", l_code}, {"net_advert", l_advert},
    {"net_scan", l_scan}, {"net_rooms", l_rooms}, {"net_join", l_join}, {"net_send", l_send}, {"net_recv", l_recv},
    {"net_address", l_address}, {"net_server", l_server}, {"net_name", l_name}, {"keyboard", l_keyboard}, {NULL, NULL}};
void net_register(lua_State *l) { lua_pushglobaltable(l); luaL_setfuncs(l, NET, 0); lua_pop(l, 1); }
void net_shutdown(void) { close_all(); }
