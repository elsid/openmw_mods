# Load while teleporting crash

Reproduces a crash when a game is loaded while objects are being teleported. From the main menu, starts a new game, puts
the player into the Museum of Wonders and saves; then, one step per frame, spawns a landracer next to the player, opens
a door of the_hub, teleports the landracer onto the player and loads the save. Needs
[example-suite](https://gitlab.com/OpenMW/example-suite) content: `template.omwgame`, `landracer.omwaddon` and
`the_hub.omwaddon`.

```bash
openmw --data load_while_teleporting_crash/data --content load_while_teleporting_crash.omwscripts
```
