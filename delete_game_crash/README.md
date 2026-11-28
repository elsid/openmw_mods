# menu.deleteGame crash

Reproduces a crash in `menu.deleteGame`: from the main menu, starts a new game, saves it, deletes the save right away
and quits.

```bash
openmw --data delete_game_crash/data --content delete_game_crash.omwscripts
```
