# Issue 9401 benchmark

Measures [#9401](https://gitlab.com/OpenMW/openmw/-/work_items/9401): the frame rate in Tamriel Rebuilt dropped in
OpenMW 0.50. Needs Morrowind with Tribunal and Bloodmoon, Tamriel_Data and Tamriel Rebuilt. Linux only. The scripts
use only the Lua API of OpenMW 0.49, so both versions can run them.

The player hovers above the market street of Old Ebonheart. With `SCENARIO=measure` (the default), the view stays
fixed for 1000 warmup frames and 3000 measured frames; with `SCENARIO=scan` it makes one full turn, to choose a view.

The mod is in `data`. `run_benchmark.sh` runs one build once, in a configuration of its own (your OpenMW settings and
saves are not touched)
and checks that the run is valid:

```bash
OPENMW_CFG=~/.config/openmw/openmw.cfg ./run_benchmark.sh 0.49 <openmw dir> vd25
```

`OPENMW_CFG` is an `openmw.cfg` of a Tamriel Rebuilt setup: data directories, fallback values and, unless
`CONTENT=reporter`, the content list. `<openmw dir>` is the directory with the `openmw` binary and its `resources`.
The `reporter` variant uses the settings attached to the issue by its reporter, in `reporter_settings.cfg`. The comment
at the top of the script lists the other variants and the environment variables.

`run_series.sh` runs several builds in turn, a given number of times, so a slow drift of the machine affects all of them
alike:

```bash
./run_series.sh vd25 5 run 0.49=<openmw 0.49 dir> 0.50=<openmw 0.50 dir>
```

`analyze.py` prints frame time statistics of the measured frames (`pip install click`):

```bash
./analyze.py --variant vd25 0.49 0.50
```

Results go to `issue_9401_output` in the current directory, or to `OUTPUT`.
