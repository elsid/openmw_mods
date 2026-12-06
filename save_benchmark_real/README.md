# Save benchmark on a real save

Loads a real save with the content files and mods of an OpenMW config, waits for the game to settle and times saves
to a new slot. It is the [`save_benchmark`](../save_benchmark) mod for a game state that is not generated: the logs
have the same `SAVE_BENCHMARK` lines, and that mod's `save_benchmark_report.py` reports them.

`data` holds the menu script that loads the save and saves, and the global and player scripts that log when their
`onSave` runs. `run_save_benchmark_real.sh` runs every binary in its own output directory: it snapshots `openmw.cfg`
and `settings.cfg` of the config once, copies the save into the run's user data, adds this mod and a generated
`config.lua` as data directories, sets a 1280x720 window without vsync and frame limit, turns the navigator off, and
runs `openmw` with `--replace config`, `--no-sound` and a fixed random seed.

## Running

```
SAVE=<save>.omwsave ./run_save_benchmark_real.sh base=<openmw> change=<openmw>
```

The first label is the baseline. With more than one binary every binary runs twice, in the given order and then
reversed. The report needs Python 3.10 or newer with `click` and `termtables`. Environment variables, described at the
top of the script, change the save count, the spacing, the settle time, the rounds, the output directory (by default
`save_benchmark_real_output/<timestamp>`), the config and the report script. `FAIL_WRITE=1` puts directories in place
of the slot's file and its temporary file, so every save fails to write.
