# Failed load pause

Reproduces a game that stays paused after a failed load: from the main menu, starts a new game, saves it, requests a
load of that save and deletes it in the same frame, so the load fails and leaves the main menu with the "Loading failed"
message box. Then starts another new game without answering the box and checks for 3 seconds whether simulation time
passes. Needs game content that can start a new game.

```bash
openmw --data failed_load_pause/data --content failed_load_pause.omwscripts
```

The log gets a line starting with `OK:` when the second game runs, one starting with `FAIL:` when it stays paused, and
openmw quits either way.

The same in the console (`luam`), in a game, as one line: a save, a load of it deleted in the same frame, then a new
game 2 seconds later, which stays paused under the "Loading failed" box.

```lua
menu.saveGame('failed load'); async:newUnsavableRealTimeTimer(1, function() local dir = menu.getCurrentSaveDir(); for slot, save in pairs(menu.getSaves(dir)) do if save.description == 'failed load' then menu.loadGame(dir, slot); menu.deleteGame(dir, slot) end end; async:newUnsavableRealTimeTimer(2, function() menu.newGame({ bypass = true }) end) end)
```
