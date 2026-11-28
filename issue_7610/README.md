# Issue 7610 benchmark

Measures [#7610](https://gitlab.com/OpenMW/openmw/-/work_items/7610): `ObjectPaging::blacklistObject` scans the whole
object paging cache, and its fix [!5665](https://gitlab.com/OpenMW/openmw/-/merge_requests/5665). Needs Morrowind with
Tribunal and Bloodmoon. Linux only.

The scenario has three phases, counted in frames:

1. travel: the player is teleported along the coast of Vvardenfell and stays a few frames at every stop, which builds
   up the object paging cache;
2. still: the player hovers over the last stop;
3. blacklist: every few frames a batch of statics of the active grid is scaled, and each of them is blacklisted.

The mod is in `data`. `run_benchmark.sh` runs one build once, in a configuration of its own (your OpenMW settings and
saves are not touched)
and checks that the run is valid:

```bash
OPENMW_CFG=~/.config/openmw/openmw.cfg ./run_benchmark.sh base <openmw dir> vd25_e600
```

`OPENMW_CFG` is an `openmw.cfg` with the Morrowind data directories and fallback values, such as the one the OpenMW
wizard writes; its content list is replaced. `<openmw dir>` is the directory with the `openmw` binary and its
`resources`. The comment at the top of the script lists the variants and the environment variables that change the
scenario, enable `perf record` or preload an allocator.

`run_series.sh` runs several builds in turn, a given number of times, so a slow drift of the machine affects all of them
alike:

```bash
./run_series.sh vd25_e600 5 run base=<base openmw dir> change=<change openmw dir>
```

`analyze.py` prints the results (`pip install click`):

```bash
./analyze.py timing base change
./analyze.py perf base change
```

Results go to `issue_7610_output` in the current directory, or to `OUTPUT`.
