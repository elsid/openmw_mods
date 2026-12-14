# Save once

Starts a new game, saves it once 3 s later with `menu.saveGame` and quits 3 s after that. A fixed workload for
looking at one save from outside, for example with `perf` or in the log (`Making a screenshot for saved game` to
`Writing saved game` is the screenshot). Works with any content that can start a new game.

```bash
openmw --data save_once/data --content save_once.omwscripts
```

The log gets `CHECK: saving the game`, then `OK: saved the game once`, and openmw quits.
