# A userdata as the events of a UI layout is iterated as a table

In the main menu, calls `ui.create` with a vector as `events`. When the element is made, the engine iterates the
userdata with `lua_next` as if it were a table (`LuaUi::setEventCallbacks`): on an AddressSanitizer build a
`heap-buffer-overflow` in `lj_tab_next` or a SIGSEGV in `luaL_ref` with the garbage it read, depending on what follows
the userdata in memory; without it the read goes past the userdata. Needs no game.

```bash
openmw --data ui_events_userdata_crash/data --content ui_events_userdata_crash.omwscripts
```

The log gets `CHECK: ui.create returned ...`, then `OK: the element with a vector as events did not crash` and openmw
quits, unless it crashes.

The same in the console (`luam`), from the main menu or in a game:

```lua
ui.create({ layer = 'Windows', events = util.vector3(1, 2, 3) })
```
