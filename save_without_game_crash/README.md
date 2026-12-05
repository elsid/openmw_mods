# menu.saveGame without a game crash

Checks that `menu.saveGame` fails with a Lua error instead of crashing when there is no game (`menu.STATE.NoGame`):
calls `menu.saveGame` in the first frame of the main menu, before any game is started or loaded, prints the verdict
and quits. Works with any game content.

```bash
openmw --data save_without_game_crash/data --content save_without_game_crash.omwscripts
```

The log gets `OK: menu.saveGame without a game failed with the expected error` from a fixed engine, a line starting
with `FAIL:` when the call succeeds or fails with another error, and nothing from an engine that crashes.
