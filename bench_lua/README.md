# Lua micro-benchmark

On frames 50 to 59, times a million calls of `util.remap` (C++), of the same function written in Lua and of
`math.random`, and a thousand golden section searches in Lua, and prints each duration to `openmw.log`. `setup.mwscript`
makes the player fly so nothing else happens.

```bash
openmw --skip-menu --data bench_lua/data --content bench_lua.omwscripts \
    --script-run bench_lua/setup.mwscript
```

`openmw.cfg` is a configuration layer from an older test setup: it skips the menu and keeps the configuration and user
data in `test_workdir`. As a layer after a configuration with game data (`--replace=config --config <game> --config
bench_lua`) it drops the game data.
