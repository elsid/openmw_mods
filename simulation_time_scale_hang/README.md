# A huge simulation time scale hangs the animation update

Starts a new game; the global script sets the simulation time scale to `2^31`. A frame soon after never ends: the animation
update advances each looping animation one loop at a time over the scaled frame duration (`Animation::runAnimation`),
and at this scale the `float` time no longer moves by a loop. Smaller scales such as `1e7` hang only with some
content. Needs game content that can start a new game.

```bash
openmw --data simulation_time_scale_hang/data --content simulation_time_scale_hang.omwscripts
```

The log gets `CHECK: world.setSimulationTimeScale(2.14748e+09)`, then `OK: the game ran 100 frames with ...` and
openmw quits, unless it hangs.

The same in the console (`luag`), in a game:

```lua
world.setSimulationTimeScale(2^31)
```
