# The mwscript of an object that Lua teleports into an inactive cell runs

Starts a new game, creates two `Hub_WeatherStone` activators (the record has the mwscript `WeatherStone`) with
`world.createObject`, teleports one into exterior cell (40, 40), far from the player, and the other next to the
player. 30 frames later it reads `world.mwscript.getLocalScript(object).isRunning` of both. Only the script of an
object in an active cell should run; the engine runs both. Needs example-suite content (`the_hub.omwaddon`).

```bash
openmw --data teleport_inactive_cell_mwscript/data --content teleport_inactive_cell_mwscript.omwscripts
```

The log gets two `CHECK:` lines, then `OK: only the script of the object in an active cell runs` or
`FAIL: the script of the object teleported into the inactive exterior cell (40, 40) runs`, and openmw quits. A `FAIL`
saying that the script next to the player does not run either means the check tells nothing.
