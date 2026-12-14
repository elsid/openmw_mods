# A settings page registered in a coroutine is read after the coroutine is freed

Starts a new game; the player script registers a settings page inside a coroutine. Then starts another new game, which
frees the old player script's Lua objects, the coroutine among them, while the engine keeps the page as a table made
on that coroutine. Comparing or releasing the page (`LuaUi::removeSettingsPage`, `LuaUi::clearSettings`) then uses the
freed coroutine: at the second new game or, at the latest, when openmw quits (`~LuaManager`). On an AddressSanitizer
build with the Lua profiler on (`[Lua] lua profiler = true` in `settings.cfg`, which allocates Lua objects with
`malloc`) AddressSanitizer reports a `heap-use-after-free` at the second new game with the stacks of the use, the free
and the allocation; without the profiler a SIGSEGV with no usable stack, often only at quit; without
AddressSanitizer the crash is not certain. Needs game content that can start a new game.

```bash
openmw --data settings_page_coroutine_crash/data --content settings_page_coroutine_crash.omwscripts
```

The log gets `CHECK: the player script registered a settings page in a coroutine ...`, then `CHECK: quitting ...`; a
fixed engine then quits with exit code 0, an affected one crashes.

The same in the console, in a game: `luap`, then

```lua
coroutine.wrap(function() ui.registerSettingsPage({ name = 'page in a coroutine' }) end)()
```

then a new game from the main menu or with `luam` and `menu.newGame({ bypass = true })`, then quit.
