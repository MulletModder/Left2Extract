#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"
#include <stdio.h>
int main(int c, char **v) {
  lua_State *L = luaL_newstate(); luaL_openlibs(L);
  for (int i = 2; i < c; i++) { lua_pushstring(L, v[i]); lua_setglobal(L, i == 2 ? "ARG1" : "ARG2"); }
  if (luaL_dofile(L, v[1]) != LUA_OK) { fprintf(stderr, "%s\n", lua_tostring(L, -1)); return 1; }
  return 0;
}
