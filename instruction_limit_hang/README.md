# The Lua instruction limit does not stop a compiled loop

With the Lua profiler on, a Lua call that runs more than `instruction limit per call` instructions should fail with an
error. A loop that LuaJIT compiles is never stopped: in the main menu the menu script runs `while true do end` and
openmw hangs. Needs no game, and in `settings.cfg`:

```
[Lua]
lua profiler = true
```

```bash
openmw --data instruction_limit_hang/data --content instruction_limit_hang.omwscripts
```

The log gets `CHECK: an endless loop with the instruction limit`, then `OK: the instruction limit stopped the loop:
...` and openmw quits, unless it hangs.

The same in the console (`luam`), with the setting above:

```lua
while true do end
```
