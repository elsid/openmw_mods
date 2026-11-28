-- OpenMW runs every script in its own LuaJIT environment and hands out its API through require, so keep script state
-- in locals and the standard library is all the globals there are.
std = "luajit"
max_line_length = 120
