# A new game during character generation crashes

Starts a new game with character generation (`menu.newGame()`), waits until the name dialog of character generation
is open (the UI mode `ChargenName`, at most 120 seconds), starts another new game with character generation and quits
10 seconds after it. Needs Morrowind content: `Morrowind.esm` and the fallbacks of `Morrowind.ini` in `openmw.cfg`.

```bash
openmw --data new_game_during_chargen_crash/data --content new_game_during_chargen_crash.omwscripts
```

The log gets `CHECK: second new game during character generation, UI modes: [...]`, the modes at the second request,
then `OK: a new game during character generation did not crash` from a fixed engine and nothing more from an engine
that crashes.
