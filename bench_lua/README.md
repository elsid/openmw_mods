# Lua micro-benchmark

A test suite for `scripts/integration_tests.py` of an OpenMW checkout, on
[example-suite](https://gitlab.com/OpenMW/example-suite) content. Each test times a million calls of `util.remap` (C++),
of the same function written in Lua or of `math.random`, or a thousand golden section searches in Lua, prints the
duration to the log as `bench_lua <name> calls=<n> seconds=<s>` and checks the results. From the root of an OpenMW
checkout:

```bash
scripts/integration_tests.py --omw <openmw binary> \
    --config <example-suite> --data <example-suite>/game_template/data \
    --data scripts/data/integration_tests/testing_util \
    <openmw_mods>/bench_lua
```
