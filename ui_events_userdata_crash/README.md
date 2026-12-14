# A userdata as the events of a UI layout is iterated as a table

In the main menu, calls `ui.create` with a vector as `events`. When the element is made, the engine iterates the
userdata with `lua_next` as if it were a table (`LuaUi::setEventCallbacks`), past the end of the userdata. On an
AddressSanitizer build with the Lua profiler on (`[Lua] lua profiler = true` in `settings.cfg`, which allocates Lua
objects with `malloc`) AddressSanitizer reports a `heap-buffer-overflow` in `lj_tab_next`; without the profiler
LuaJIT's own allocator hides the read and the garbage it read crashes later, a SIGSEGV in `luaL_ref`. Needs no game.

```bash
openmw --data ui_events_userdata_crash/data --content ui_events_userdata_crash.omwscripts
```

The log gets `CHECK: ui.create returned ...`, then `OK: the element with a vector as events did not crash` and openmw
quits, unless it crashes.

The same in the console (`luam`), from the main menu or in a game:

```lua
ui.create({ layer = 'Windows', events = util.vector3(1, 2, 3) })
```
