// one console with the real net.c, in real time. usage: udp <node> <script.lua> (run several at once)
#include "world.h"
#include "net.h"
#include "../../source/lua/lauxlib.h"
#include "../../source/lua/lualib.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
static float F(lua_State *l, int i) { return luaL_checknumber(l, i); }
static int l_map_load(lua_State *l) { world_load(!strncmp(luaL_checkstring(l, 1), "mall", 4) ? "maul" : "town"); return 0; }
static int l_collide(lua_State *l) {
    CollideResult r = world_collide(F(l, 1), F(l, 2), F(l, 3), F(l, 4), F(l, 5), F(l, 6), luaL_optnumber(l, 7, .3), luaL_optnumber(l, 8, 1.6));
    lua_pushnumber(l, r.x); lua_pushnumber(l, r.y); lua_pushnumber(l, r.z); lua_pushboolean(l, r.ground); lua_pushboolean(l, r.wall); lua_pushboolean(l, r.ceil); return 6;
}
static int l_ray(lua_State *l) {
    float x = 0, y = 0, z = 0, d = F(l, 7); bool h = world_raycast(F(l, 1), F(l, 2), F(l, 3), F(l, 4), F(l, 5), F(l, 6), F(l, 7), &x, &y, &z, &d);
    lua_pushboolean(l, h); lua_pushnumber(l, x); lua_pushnumber(l, y); lua_pushnumber(l, z); lua_pushnumber(l, h ? d : F(l, 7)); return 5;
}
static int l_sleep(lua_State *l) { usleep(luaL_checkinteger(l, 1)); return 0; }
int main(int c, char **v) {
    lua_State *s = luaL_newstate(); luaL_openlibs(s); world_load("town");
    lua_register(s, "c_map_load", l_map_load); lua_register(s, "c_map_collide", l_collide); lua_register(s, "c_map_raycast", l_ray); lua_register(s, "usleep", l_sleep);
    lua_pushinteger(s, atoi(v[1])); lua_setglobal(s, "NODE"); lua_pushboolean(s, 1); lua_setglobal(s, "REALNET");
    net_register(s);
    if (luaL_dofile(s, v[2])) { fprintf(stderr, "console %s: %s\n", v[1], lua_tostring(s, -1)); return 1; }
    net_shutdown(); return 0;
}
