#pragma once
#include "lua/lua.h"
void net_register(lua_State *l);    // adds the net_* functions the co-op script uses
void net_shutdown(void);
