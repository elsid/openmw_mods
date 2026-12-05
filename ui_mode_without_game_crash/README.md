# Interface UI mode without a game crash

Reproduces crashes in the map and inventory windows: in the first frame of the main menu, before any game is started or
loaded (`menu.STATE.NoGame`), sets the UI mode stack to `Interface` (inventory, map, magic and stats windows) with the
internal `ui._setUiModeStack`. The map window then reads the active cell and the inventory window its item model,
neither of which exists before a game. Works with any game content.

```bash
openmw --data ui_mode_without_game_crash/data --content ui_mode_without_game_crash.omwscripts
```

The log gets `OK: the Interface UI mode without a game did not crash in 10 frames` and openmw quits when the engine
survives, and nothing when it crashes.
