# A creature without walk animations does not move with a travel package

Starts a new game, puts the player into `Corprusarium Bowels` and gives two actors there a travel package for 10 s:
the creature `yagrum bagarn`, whose model has no walk or run animations, to where the NPC `uupse fyr` stands, and
`uupse fyr` 200 units further away from him. Then it compares how far each moved. Upstream issue 9440: in Morrowind
he walks, in OpenMW he stays almost in place. Needs Morrowind content (`Morrowind.esm` with the fallbacks of
`Morrowind.ini`).

```bash
openmw --data creature_without_walk_animation/data --content creature_without_walk_animation.omwscripts
```

The log gets two `CHECK:` lines with the distances, then `OK: yagrum bagarn moved with a travel package` or
`FAIL: yagrum bagarn, which has no walk animation, did not move with a travel package`, and openmw quits. A `FAIL`
saying that the control `uupse fyr` did not move either means the check tells nothing.
