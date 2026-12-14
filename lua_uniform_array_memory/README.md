# Memory grows with every Lua write of a post-processing array uniform

Starts a new game, loads and enables the post-processing shader `lua_uniform_array_memory` (in `data/shaders`, a
pass-through with a non-static `vec4` array uniform of 176 elements), waits 15 s, then calls
`shader:setVector4Array` 50 times a frame for 10 s and keeps running until 35 s after the start. Upstream issue 9339:
every write is also stored in the YAML tree of `shaders.yaml`, whose replaced nodes stay allocated, so the resident
memory of openmw grows with the writes and does not go down afterwards; the last values are written to `shaders.yaml`
on exit. Works with any content that can start a new game.

Post-processing has to be on: `settings.cfg` next to this file has `[Post Processing] enabled = true`.

```bash
openmw --data lua_uniform_array_memory/data --content lua_uniform_array_memory.omwscripts
```

The log gets a `CHECK:` line when the shader is enabled, one when the writes start and one with the number of calls
when they end, then `OK: ran for the whole time`, and openmw quits. Compare the resident memory of openmw (for
example `VmRSS` in `/proc/<pid>/status`, sampled while it runs) between the 15 s without writes and the 10 s with
them.
