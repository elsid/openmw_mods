# Navmesh random points

On every update, finds the navmesh position nearest to the player and a random point on the navmesh within 4096 units of
it, and places a pillow there. Loads the navmesh queries and shows where the random points land. Needs Morrowind for the
pillow. `setup.mwscript` makes the player fly.

```bash
openmw --skip-menu --data navmesh/data --content navmesh.omwscripts \
    --script-run navmesh/setup.mwscript
```

`openmw.cfg` is a configuration layer from an older test setup: it skips the menu and keeps the configuration and user
data in `test_workdir`. As a layer after a configuration with game data (`--replace=config --config <game> --config
navmesh`) it drops the game data.
