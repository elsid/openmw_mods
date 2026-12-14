# A weather record kept by a menu script is read after a failed load freed it

Starts a new game, saves it, keeps `core.weather.records[1]` in a menu script, requests a load of the save and deletes
it before the load runs, so the load fails and the game returns to the main menu, then reads the record. If the failed
load destroys the weathers the record points to, the read is a use after free: AddressSanitizer reports a
`heap-use-after-free` or `heap-buffer-overflow` in `ESM::RefId::toDebugString`; without it the read gives whatever
took the memory. Needs game content that can start a new game. The new game case is `weather_record_crash`, the load
case `weather_record_load_crash`.

```bash
openmw --data weather_record_failed_load_crash/data --content weather_record_failed_load_crash.omwscripts
```

The log gets `CHECK: kept the weather record ...`, then `OK: the kept weather record after a failed load: ...` and
openmw quits, unless the read crashes. A failed load also shows an error message box, which does not stop the script.
