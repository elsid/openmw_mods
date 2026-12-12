# Lua API probe

Calls entries of the OpenMW Lua API in states of the game that tests usually keep fixed: no game, a failed load, a
dead player, the main menu over a running game, a new game or a load requested in the same frame. Each call is a
*cell*: a context, a state and a piece of Lua. The probe records for each cell whether the call returned, raised a Lua
error, crashed openmw or hung it, and whether the game still runs afterwards. Its other mode lists the *surface*: every
name a script context can reach from the packages it can require.

Uses [example-suite](https://gitlab.com/OpenMW/example-suite) content or any other; no Morrowind data is needed.

## Cells

A table of cells is a TSV file with the columns `id`, `context`, `state` and `code`; lines starting with `#` are
comments. `context` is `menu`, `global`, `player` or `load`. `state` is one of:

| State | Set up by the menu script before the cell |
|---|---|
| `noGame` | nothing: the main menu at startup; only the first cell of an openmw process can have it |
| `failedLoad` | a new game, a save, its load and its deletion in one frame: the main menu after a failed load, with its error box |
| `running` | a new game |
| `deadPlayer` | a new game, the player's health set to 0 by a global script, until the menu state is `Ended` |
| `mainMenuOverGame` | a new game, then the UI mode stack set to `MainMenu` |
| `newGameRequested` | a new game, then another one requested; the cell runs in the same frame |
| `loadRequested` | a new game, a save, then its load requested; the cell runs in the same frame |
| `chargen` | a new game with character generation, 30 frames later; with content that has none, a running game |

or a comma-separated list of them, or `*` for all of them (for `global` and `player` cells, all states with a game).
A `load` cell runs in `onContentFilesLoaded` of a load script, before the menu exists; its state must be `noGame`.
`code` is the body of a Lua `function(probe)` run in the context once the state is set up; what it returns or raises is
recorded. It may yield to let frames pass. `probe.context` is the context name, and in global and player cells
`probe.player` is the player (a `GameObject` or `self`). The Lua sandbox of OpenMW has no `load`, so the runner writes
the cells into a Lua module, `probe_config.lua`, that the scripts of the mod `require`. Example:

```
id	context	state	code
menu.saveGame	menu	*	return require('openmw.menu').saveGame('probe')
ui._setUiModeStack.Interface	menu	noGame,failedLoad	return require('openmw.ui')._setUiModeStack({'Interface'})
types.Actor.getSelectedSpell	global	running	return require('openmw.types').Actor.getSelectedSpell(probe.player)
```

`cells/menu_states.tsv` calls every function of the packages a menu script can require, with valid arguments, except
the two `quit`s and the `core.weather` getters, which need a cell object that a menu script cannot get.

Helpers a cell gets as `probe`, besides `context` and `player`: `probe.frames(n)`, and `probe.note(text)`, which
writes a line of any length to `notes.tsv`. Menu cells also get events and checks that span contexts:

- `probe.newGame()`, `probe.save(description)` (returns dir and slot), `probe.load()` (a save and its load),
  `probe.loadSlot(dir, slot)`, `probe.failLoad()` (a save, its load and its deletion), `probe.killPlayer()`;
- `probe.global(name, data)`: a helper of `global.lua` (`createSpell`, `createEnchantment`, `spawnNpc`, ...) and its
  result;
- `probe.change(context, name)`: a change of the session from `changes.lua`, made in the global or player context;
- `probe.npc(name)`: an action of `changes.lua` run by the local script of an NPC next to the player (created like the
  player, from a new record, with a dagger and a spell; a chest stands next to it);
- `probe.snapshot()`: everything the menu, global and player contexts read about the session (every `get`/`is`
  function of their packages with no argument or the player, control switches, weather, mwscript globals, ...;
  values that change by themselves are left out), and `probe.diff(before, after)`, which notes each difference and
  returns their number and names.

The tables besides `menu_states.tsv`: `lifetime.tsv` keeps a value (a record, a file, a UI element, an object, an
inventory, ...) across an event that may free what it points to and then uses it; `leftovers.tsv` makes a change and
compares snapshots across a new game, a load or a failed load (run with `--batch 1`); `subjects.tsv` makes an NPC act
and compares snapshots before and after. `candidates.tsv` holds single cells for suspicions read from the engine's code: a
value of the wrong kind, a pair of calls in one frame, a handler that calls back into the engine. `bad_return.lua` and
`bad_handlers.lua` are custom scripts that return a userdata where a table is expected. `walks.tsv` runs random walks over
the menu API (`walk.lua`): new games, saves, loads, loads of a save deleted in the same frame, deletions and the
player's death, checked against a model of the menu state and the number of saves. `arguments.tsv` calls every package function of the
surface with 26 classes of wrong values (`fuzz.lua`). `ui_modes.tsv` adds every UI mode over every other one;
`handlers.tsv` makes calls inside `onSave` and `onLoad` and sets timers while the world is paused; `callbacks.tsv` makes
callbacks raise errors, yield or change what they handle, reaches the Lua memory limit and uses values made in
collected coroutines; `persistence.tsv` checks what a save and its load keep, with values of every kind returned from
`onSave`; `repeat.tsv` repeats calls thousands of times; `random.tsv` makes random calls with random arguments
(`random.lua`). `kinds.tsv` calls every function of each `types` package on an object of every kind (`kinds.lua`:
one of each type the content has records of, a dead creature, a disabled item, items in a container and an
inventory, the player, a removed object) and sets every UI property and external value of each widget type to values
of every kind (`widgets.lua`). `order.tsv` puts a deferred and an immediate call on one target into one frame, makes
calls twice in one frame and repeats operations that failed, among them loads of the saves given with `--user_file`
in the save directory `damaged`. The sandbox has no `collectgarbage`: cells that need a collection make garbage until one is likely.

These tables use example-suite ids. `morrowind.tsv` needs Morrowind content (`Morrowind.esm`, `Tribunal.esm`,
`Bloodmoon.esm` and the fallbacks of `Morrowind.ini` in an `openmw.cfg` given with `--config`): character generation,
soul gems, NPCs in factions, service modes on an NPC. `menu_states.tsv` and `ui_modes.tsv` also run with
`--state chargen` on it. The dagger and the chest of `spawnNpc` and `changes.lua` use the example-suite ids when the content has them, else
Morrowind ones, else the first weapon and container records.

openmw runs with the Lua profiler on and a Lua memory limit of 256 MiB, as in OpenMW's integration tests.

After each cell the menu script lets `--frames` frames pass, then records the menu state and whether the simulation
time advances during one more second (`Running advancing`, `NoGame still`, ...). For each context and state
the runner adds a baseline cell with no code; a cell whose record differs from its baseline is listed: the call
may have left the game paused or ended it.

## Running

Needs Python 3.10 or newer with `click`, and a virtual X server such as `xvfb-run` (the window opens there). With
example-suite:

```
xvfb-run -a -s '-screen 0 640x480x24' python3 run_lua_api_probe.py cells \
    --openmw <openmw> --config <example-suite> \
    --data <example-suite>/game_template/data --data <example-suite>/the_hub/data \
    --data <example-suite>/example_animated_creature/data \
    --content template.omwgame --content landracer.omwaddon --content the_hub.omwaddon \
    --cells cells/menu_states.tsv --output lua_api_probe_output
```

`--config <example-suite>` adds the `settings.cfg` of example-suite as a config layer. `--state`, `--context` and
`--id_filter REGEX` choose cells. Each openmw gets its own directory under `<output>/runs/` with its `openmw.cfg`,
`settings.cfg`, user data, `openmw.log` and output, so saves the cells make or delete stay there. `results.tsv` has
one row per cell: `result` is `returned`, `error`, `crash`, `hang`, `not_run` (a global or player cell got no answer,
e.g. because the game is paused), `setup_failed` or `lost` (openmw died outside of a cell); `detail` holds the values,
the error, or the signal and frames. `logged_errors` counts the error lines (`Lua error` and every line logged at
level E) printed during the cell and how many of them its baseline cell didn't print; the summary lists cells with
such new lines. A summary of the crashes, hangs and differences from the baselines is printed.

- `--batch N` (default 1) runs up to N cells of one state in one openmw and sets the state up again before each one:
  faster, but a cell can leave something behind for the next one. A crash or hang ends a batch; its remaining cells
  run in a new openmw.
- openmw runs with its crash catcher off. On an AddressSanitizer build (`ASAN_OPTIONS` from the environment) the
  report gives the frames of a crash. Otherwise a crashed cell runs once more with the crash catcher on and
  `OPENMW_DEBUGINFOD=OFF`, and the frames below the signal handler in its `openmw-crash.log` are recorded
  (`--no_crash_frames` skips that).
- `--timeout` (default 60 seconds without output) is what counts as a hang.
- `--user_file NAME=PATH` copies a file to `NAME` in the directory of each run (its user config and user data) before
  openmw starts: a damaged `player_storage.bin` or `global_storage.bin`, a save under `userdata/saves/`. Repeatable.

The surface:

```
xvfb-run -a -s '-screen 0 640x480x24' python3 run_lua_api_probe.py surface --openmw <openmw> ... --output surface_output
```

writes `surface.tsv`: context (`load`, `menu`, `global`, `player`), name and type, one row each, sorted. Names are
found by iterating the package tables, so they include internal names starting with `_`; methods of userdata types
(objects, records, UI elements) can't be iterated and are missing. Two files from two engine versions show with
`diff` what changed.
