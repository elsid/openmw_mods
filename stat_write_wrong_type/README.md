# A stat write of a wrong type makes every later stat write a no-op

Starts a new game; the player script writes `'x'` to its health, which logs `Error in DelayedAction StatUpdateAction`,
then writes its strength 9 frames later, and a global script reads the strength 10 frames after that. The strength
write is lost: the failed write leaves the script's stat cache non-empty, so no later stat write of the actor is
applied. Needs game content that can start a new game.

```bash
openmw --data stat_write_wrong_type/data --content stat_write_wrong_type.omwscripts
```

The log gets a line starting with `OK:` when the second write took effect, one starting with `FAIL:` when it is lost,
and openmw quits.

The same in the console, in a game: `luap`, then one line at a time

```lua
types.Actor.stats.dynamic.health(self).current = 'x'
types.Actor.stats.attributes.strength(self).base = 100
```

then `luag` and `types.Actor.stats.attributes.strength(world.players[1]).base`, which prints the old value.
