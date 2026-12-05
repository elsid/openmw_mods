# Stale record crash

Reproduces a use-after-free of a record kept by a menu script across games: from the main menu, starts a new game,
creates a spell with `world.createRecord` in a global script, takes its record from `core.magic.spells.records` in the
menu script, starts another new game and reads the record's `name` in each of the next 10 frames. Starting the second
game frees the records created in the first one, while menu scripts keep running with what they hold. Needs game content
that can start a new game.

```bash
openmw --data stale_record_crash/data --content stale_record_crash.omwscripts
```

The log gets a line starting with `OK:` when the record still has its name or reading it fails with a Lua error, a line
starting with `FAIL:` when it reads another name, and nothing when the engine crashes. Reading freed memory doesn't
always crash or change the name: an `OK:` line from a build without AddressSanitizer is no proof of a fix.
