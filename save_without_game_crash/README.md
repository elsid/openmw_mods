# menu.saveGame without a game crash

Reproduces a crash in `menu.saveGame` when there is no game (`menu.STATE.NoGame`): calls `menu.saveGame` in the first
frame of the main menu, before any game is started or loaded. Works with any game content.

```bash
openmw --data save_without_game_crash/data --content save_without_game_crash.omwscripts
```

Without the crash, the call fails with a Lua error in every frame and openmw stays in the main menu.
