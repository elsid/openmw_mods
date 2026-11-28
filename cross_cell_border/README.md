# Cross cell border benchmark

Moves the player at high speed over the exterior along a rectangular spiral, crossing a cell border every few seconds,
and quits after 60 seconds of simulation time. Measures loading cells while moving. Start in an exterior cell; `3,6` is
about the centre of the Morrowind worldspace. `setup.mwscript` makes the player fly above the ground and disables
collisions.

```bash
openmw --skip-menu --no-grab --start '3,6' \
    --data cross_cell_border/data --content cross_cell_border.omwscripts \
    --script-run cross_cell_border/setup.mwscript
```

To keep your own configuration and saves out of it and to record frame times, use a separate configuration directory
with the game data and an OSG stats file:

```bash
OPENMW_OSG_STATS_FILE=/tmp/openmw.stats.log OPENMW_OSG_STATS_LIST='times;resource' \
openmw --skip-menu --no-grab --replace config --config <config dir> --user-data <user data dir> \
    --start '0,-3' \
    --data cross_cell_border/data --content cross_cell_border.omwscripts \
    --script-run cross_cell_border/setup.mwscript
```

The cell size in `data/player.lua` is the one of Morrowind (8192). For ESM4 games such as Oblivion, set it to 4096 and
start in one of their exterior cells, for example `--start BravilRiver07`.

It was proposed for OpenMW in [!3101](https://gitlab.com/OpenMW/openmw/-/merge_requests/3101).
