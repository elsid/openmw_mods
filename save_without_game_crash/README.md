# menu.saveGame without a game crash

Reproduces a crash in `menu.saveGame` when there is no game (`menu.STATE.NoGame`): in the first frame of the main menu,
before any game is started or loaded, calls `menu.saveGame` and quits. Works with any game content.

```bash
openmw --data save_without_game_crash/data --content save_without_game_crash.omwscripts
```

The log shows `state: 0` and then the crash. Without the crash it also shows `saveGame without a game:` with the result
of the call, and openmw quits.
