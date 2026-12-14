# pairs over active spells in a coroutine uses the freed coroutine

Starts a new game; the player script gets the iterator of `pairs(types.Actor.activeSpells(self))` from a coroutine,
makes enough garbage for a collection to free the finished coroutine while the iterator is still referenced, and
calls the iterator. Then starts another new game, whose full garbage collection runs the iterator's finalizer: it
releases references on the freed coroutine (`luaL_unref` <- the `__pairs` lambda in `magicbindings.cpp`). On an
AddressSanitizer build with the Lua profiler on (`[Lua] lua profiler = true` in `settings.cfg`, which allocates Lua
objects with `malloc`) AddressSanitizer reports a `heap-use-after-free` with the stacks of the use, the free and the
allocation; without the profiler a SIGSEGV with no usable stack; without AddressSanitizer the crash is not certain.
`activeEffects` behaves the same. When the coroutine and the iterator die in the same collection nothing happens.
Needs game content that can start a new game.

```bash
openmw --data active_spells_pairs_crash/data --content active_spells_pairs_crash.omwscripts
```

The log gets `CHECK: the active spells iterator outlived its coroutine ...` and `CHECK: starting a new game`, then
`OK: the collected iterator did not crash` and openmw quits, unless the second new game crashes.

The same in the console, in a game: `luap`, then

```lua
it = coroutine.wrap(function() return (pairs(types.Actor.activeSpells(self))) end)(); for _ = 1, 300000 do local _ = { 1 } end
```

then a new game from the main menu or with `luam` and `menu.newGame({ bypass = true })`.
