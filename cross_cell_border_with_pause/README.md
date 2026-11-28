# Cross cell border with pause benchmark

Like `cross_cell_border`, with still phases around the movement, to compare frame times with and without cell loading:

1. wait 10 seconds;
2. move along a rectangular spiral for 80 seconds;
3. move back to the start position;
4. turn to the starting direction and wait 10 seconds.

```bash
openmw --skip-menu --no-grab --start '3,6' \
    --data cross_cell_border_with_pause/data --content cross_cell_border_with_pause.omwscripts \
    --script-run cross_cell_border_with_pause/setup.mwscript
```
