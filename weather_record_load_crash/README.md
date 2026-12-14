# A weather record kept by a menu script is read after a load freed it

Starts a new game, saves it, keeps `core.weather.records[1]` in a menu script, loads the save and reads the record. If
the load destroys the weathers the record points to, the read is a use after free: AddressSanitizer reports a
`heap-use-after-free` or `heap-buffer-overflow` in `ESM::RefId::toDebugString`; without it the read gives whatever
took the memory. Needs game content that can start a new game. The new game case is `weather_record_crash`, the failed
load case `weather_record_failed_load_crash`.

```bash
openmw --data weather_record_load_crash/data --content weather_record_load_crash.omwscripts
```

The log gets `CHECK: kept the weather record ...`, then `OK: the kept weather record after a load: ...` and openmw
quits, unless the read crashes.
