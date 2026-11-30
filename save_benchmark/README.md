# Save benchmark

Generates a game state on [example-suite](https://gitlab.com/OpenMW/example-suite) content, saves it repeatedly and
reports how long each save blocks the main thread, split into phases. No Morrowind data is needed. Tests
`save benchmark 1 MiB`, `4 MiB`, `16 MiB` and `64 MiB` produce saves of about those sizes and save the same state every
time; `save benchmark <size> changing` move one object in a different 7 % of the generated cells before every save, and
`save benchmark <size> reloading` save, load, change those cells, save and load again. `repeated saves <size>` saves 10
times 0, 100, 250, 500 and 1000 ms after the previous save returned, to show how long a save waits for the previous
one; the default filter leaves it out, select it with `--filter "^repeated saves "`. `async save benchmark <size>` is
`save benchmark <size>` with the file written in the background (`menu.saveGame` with `mode = menu.SAVE_MODE.Async`), so
the report shows the time until the file is complete next to the blocked time; a build without save modes saves as in
the sync test. The default filter leaves these out too, select them with `--filter "^async save benchmark "`. Test filters (`--filter`) are Lua
patterns: `%` escapes, and there are no groups or alternatives.

Everything the benchmark needs is in this directory:

- `run_save_benchmark.py`: runs the suite with one or more binaries and compares them, the first one is the baseline;
- `save_benchmark_report.py`: the report, run by `run_save_benchmark.py`;
- `download_openmw_package.py`: downloads the package a CI job built, for a binary given as `PROJECT@COMMIT`;
- `save_benchmark_trend.py`: prints one metric of the reports of the latest CI pipelines on a branch;
- the test suite: `openmw.cfg` and `settings.cfg`, the mod in `data` (the only directory in the VFS), and
  `make_content.py`, which generates its content file.

The scripts support Python 3.10 and newer.

Besides these, the runner needs an OpenMW source checkout for `scripts/integration_tests.py` and the `testing_util` Lua
module: the current directory, or the one given with `--openmw`. Any recent commit works, it doesn't have to be one of
the measured ones. It works the same on Windows and Linux. On a Linux machine without a display, run it under
`xvfb-run`.

## Windows

1. Install Python 3.10 or newer and Git for Windows (it includes Git LFS), then `pip install click termtables`.
2. Build `openmw` from every commit to compare, in the same configuration (`RelWithDebInfo` or `Release`), each
   installed into its own directory. A binary is the directory with `openmw.exe` and its `resources`.
3. Prepare the machine: plugged in, Windows power mode on best performance, other programs closed. Keep the output
   directory out of OneDrive-synced folders. Do not use the computer while it runs: the game windows open, play and
   close by themselves.
4. In the root of an OpenMW checkout, run, for example the 16 and 64 MiB tests of three builds:

   ```
   python <this directory>\run_save_benchmark.py ^
       --binary base=C:\openmw\base ^
       --binary fixes=C:\openmw\fixes ^
       --binary writer=C:\openmw\writer ^
       --filter "^save benchmark [16][64] MiB$"
   ```

   (`^` continues a line in `cmd`; in PowerShell use a backtick or put it on one line.) The first run clones
   example-suite into `example-suite`, about 170 MB. Every binary runs twice, in the given order and then reversed.
   Three binaries with these two tests take about 20 minutes. Your own OpenMW configuration and saves are not touched.
5. Send the printed tables and `save_benchmark_output\report.json`. If a run failed, also the
   `save_benchmark_output\<label>_<round>\save.*.log` files.

`--setting CATEGORY:NAME=VALUE` adds a setting to the suite's `settings.cfg` for every binary, for example
`--setting 'Saves:verify unchanged cells=true'`.

Instead of local builds, `--binary label=PROJECT@COMMIT` downloads the package a CI job built for that commit, by
default
the Linux one. For the Windows package add `--job Windows_Ninja_RelWithDebInfo_GroupOne
--package "OpenMW_MSVC2022_64_group-one_RelWithDebInfo_<branch>.zip"`, with `/` in the branch name replaced by `_`;
that job only runs when it is started in the pipeline.

With [uv](https://docs.astral.sh/uv/), `uv run --script run_save_benchmark.py ...` installs the packages itself.

## Reading the report

Per test and binary, medians of all saves, in ms:

- `blocked_ms`: the whole save, the freeze a player sees;
- `until_global_on_save_ms`: the screenshot and the first records;
- `cells_ms`: the cell states, most of the serialization;
- `after_player_on_save_ms`: the remaining records, the wait for the global map image and the file write, or with a
  writer thread only starting it;
- `writer_ms`: the writer thread, when the binary has one.

The differences against the first binary come with a ± from the spread between its runs; a difference within two of
those is noise.

Binaries that log the parts of a save also get an outcomes table:

- `frame_added_ms`: how much longer the saving frame is than the median of the 60 frames before the save;
- `engine_added_ms`: the same without the time in Lua `onSave` handlers (`lua_on_save_ms`), which mods decide;
- `next_frame_added_ms`: the same for the frame after the save;
- `previous_save_wait_ms`, `writer_wait_ms`: the main thread waiting for an earlier save and for the writer thread;
- `complete_ms`: from the request until the file is written;
- `peak_rss_growth_mib_max` (Linux): the largest growth of the resident memory during a save over the memory at its
  request; most saves reuse the memory freed by the previous one and grow by nothing;
- `cpu_user_ms`, `cpu_system_ms` (Linux): the main thread's CPU time during the save, against its wall time.

`--help` lists the other options: the number of rounds, the output directory, the tests to run.
