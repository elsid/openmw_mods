# A weather record kept by a menu script is read after a new game freed it

Starts a new game, keeps `core.weather.records[1]` in a menu script, starts another new game and reads the record. The
new game destroys the weathers the record points to, so the read is a use after free: AddressSanitizer reports a
`heap-use-after-free` or `heap-buffer-overflow` in `ESM::RefId::toDebugString`; without it the read gives whatever
took the memory. Needs game content that can start a new game.

```bash
openmw --data weather_record_crash/data --content weather_record_crash.omwscripts
```

The log gets `CHECK: kept the weather record ...`, then `OK: the kept weather record after a new game: ...` and
openmw quits, unless the read crashes.

The same in the console (`luam`), from the main menu or in a game, as one line:

```lua
menu.newGame({ bypass = true }); async:newUnsavableRealTimeTimer(3, function() r = core.weather.records[1]; menu.newGame({ bypass = true }); async:newUnsavableRealTimeTimer(3, function() print(tostring(r), r.name) end) end)
```
