// Runs several copies of the game in lockstep, joined by a fake network with delay, jitter and loss,
// on the real maps and collision code. usage: coop <controller.lua> [args]
#include "world.h"
#include "../../source/lua/lua.h"
#include "../../source/lua/lauxlib.h"
#include "../../source/lua/lualib.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define MAXN 5
static lua_State *N[MAXN]; static char map_of[MAXN][32]; static int now, me;
static int delay = 3, jitter = 2, loss = 0;            // frames, frames, per cent
static long bytes[MAXN], packets[MAXN]; static int biggest;
typedef struct Pkt { struct Pkt *next; int to, from, at, n; char d[]; } Pkt;
static Pkt *queue;
static void use(int i) { me = i; world_load(map_of[i]); }
static int l_map_load(lua_State *l) { const char *n = luaL_checkstring(l, 1); snprintf(map_of[me], 32, "%s", !strncmp(n, "mall", 4) ? "maul" : "town"); world_load(map_of[me]); return 0; }
static float F(lua_State *l, int i) { return luaL_checknumber(l, i); }
static int l_collide(lua_State *l) {
    CollideResult r = world_collide(F(l, 1), F(l, 2), F(l, 3), F(l, 4), F(l, 5), F(l, 6), luaL_optnumber(l, 7, .3), luaL_optnumber(l, 8, 1.6));
    lua_pushnumber(l, r.x); lua_pushnumber(l, r.y); lua_pushnumber(l, r.z); lua_pushboolean(l, r.ground); lua_pushboolean(l, r.wall); lua_pushboolean(l, r.ceil); return 6;
}
static int l_ray(lua_State *l) {
    float x = 0, y = 0, z = 0, d = F(l, 7); bool h = world_raycast(F(l, 1), F(l, 2), F(l, 3), F(l, 4), F(l, 5), F(l, 6), F(l, 7), &x, &y, &z, &d);
    if (!h) { x = y = z = 0; d = F(l, 7); }
    lua_pushboolean(l, h); lua_pushnumber(l, x); lua_pushnumber(l, y); lua_pushnumber(l, z); lua_pushnumber(l, d); return 5;
}
static int l_send(lua_State *l) {      // peer ids: 1 the host, else node + 1
    int to = luaL_checkinteger(l, 1) - 1; size_t n; const char *d = luaL_checklstring(l, 2, &n);
    if (n > 1400) return luaL_error(l, "packet of %d bytes", (int)n);
    if ((int)n > biggest) biggest = n;
    bytes[me] += n; packets[me]++;
    if (to < 0 || to >= MAXN || rand() % 100 < loss) return 0;
    Pkt *p = malloc(sizeof *p + n); p->next = NULL; p->to = to; p->from = me + 1; p->n = n; memcpy(p->d, d, n);
    p->at = now + delay + (jitter ? rand() % (jitter + 1) : 0);
    Pkt **q = &queue; while (*q) q = &(*q)->next; *q = p; return 0;
}
static int l_recv(lua_State *l) {      // recv(1e9) empties the queue, as a new socket would
    int late = luaL_optinteger(l, 1, 0);
    for (Pkt **q = &queue; *q; q = &(*q)->next) if ((*q)->to == me && (*q)->at <= now + late) {
        Pkt *p = *q; *q = p->next; lua_pushinteger(l, p->from); lua_pushlstring(l, p->d, p->n); free(p); return 2;
    }
    return 0;
}
static int c_node(lua_State *l) {      // node(i, code) -> results of running code in console i
    int i = luaL_checkinteger(l, 1); use(i);
    lua_settop(N[i], 0);
    if (luaL_loadstring(N[i], luaL_checkstring(l, 2)) || lua_pcall(N[i], 0, LUA_MULTRET, 0)) return luaL_error(l, "console %d: %s", i, lua_tostring(N[i], -1));
    int n = lua_gettop(N[i]);
    for (int k = 1; k <= n; k++) {
        if (lua_isboolean(N[i], k)) lua_pushboolean(l, lua_toboolean(N[i], k));
        else if (lua_isinteger(N[i], k)) lua_pushinteger(l, lua_tointeger(N[i], k));
        else if (lua_isnumber(N[i], k)) lua_pushnumber(l, lua_tonumber(N[i], k));
        else lua_pushstring(l, lua_tostring(N[i], k));
    }
    return n;
}
static int c_new(lua_State *l) {
    int i = luaL_checkinteger(l, 1); lua_State *s = N[i] = luaL_newstate(); luaL_openlibs(s);
    lua_register(s, "c_map_load", l_map_load); lua_register(s, "c_map_collide", l_collide); lua_register(s, "c_map_raycast", l_ray);
    lua_register(s, "c_net_send", l_send); lua_register(s, "c_net_recv", l_recv);
    lua_pushinteger(s, i); lua_setglobal(s, "NODE");
    strcpy(map_of[i], "town"); use(i);
    if (luaL_dofile(s, "tests/coop/node.lua")) return luaL_error(l, "console %d: %s", i, lua_tostring(s, -1));
    return 0;
}
static int c_net(lua_State *l) { delay = luaL_checkinteger(l, 1); jitter = luaL_checkinteger(l, 2); loss = luaL_checkinteger(l, 3); return 0; }
static int c_tick(lua_State *l) { now++; return 0; }
static int c_traffic(lua_State *l) { int i = luaL_checkinteger(l, 1); lua_pushinteger(l, bytes[i]); lua_pushinteger(l, packets[i]); lua_pushinteger(l, biggest); bytes[i] = packets[i] = 0; return 3; }
int main(int c, char **v) {
    lua_State *L = luaL_newstate(); luaL_openlibs(L);
    lua_register(L, "node", c_node); lua_register(L, "new", c_new); lua_register(L, "net", c_net); lua_register(L, "tick", c_tick); lua_register(L, "traffic", c_traffic);
    lua_newtable(L); for (int i = 2; i < c; i++) { lua_pushstring(L, v[i]); lua_rawseti(L, -2, i - 1); } lua_setglobal(L, "ARGS");
    if (luaL_dofile(L, v[1])) { fprintf(stderr, "FAILED: %s\n", lua_tostring(L, -1)); return 1; }
    return 0;
}
