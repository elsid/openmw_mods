# Async save checks

Checks of saving a game: background saves (`menu.saveGame` with `mode = menu.SAVE_MODE.Async`), the quick save key,
saves whose file fails to be written, and what the game shows and lists around them. Each check asserts what a
synchronous save gives, so a build without save modes passes them too. Uses
[example-suite](https://gitlab.com/OpenMW/example-suite) content, no Morrowind data.

Each check is a menu test of `data/menu.lua`. `run_async_save_checks.py` puts it in place of `menu.lua` in a copy of
the `test_lua_api` suite of an OpenMW checkout, adds `data/global.lua` and `data/player.lua`, and runs every check
with `scripts/integration_tests.py` of that checkout, each in its own Xvfb (`xvfb-run`, with the X11 video driver of
SDL and software rendering). Besides the test result it prints the lines the check logs (`CHECK ...`, the save
timings and errors). Some checks need more than Lua:

- `slow_rename.c`, built with `gcc` into an `LD_PRELOAD` shim, delays (`SLOW_RENAME_MS`) or fails (`FAIL_RENAME`) the
  rename of the temporary file onto the `.omwsave`, the last step of writing a save;
- before the checks every binary makes a save of a new game, which `with_failing_character.sh` copies into every
  check's user data as the character `failing`, next to a non-empty directory `saving.tmp`, so every save of that
  character fails to be written;
- `quick_save_key` presses F5 with `xdotool`, and checks about dialogs click with it;
- a check about what the screen shows gets a screenshot of the Xvfb screen (`import` of ImageMagick) and prints
  `SEE THE SCREENSHOT` instead of `PASSED`.

## Running

Needs Python 3.10 or newer with `click`, `xvfb-run`, `xdotool`, ImageMagick and `gcc`. In the root of an OpenMW
checkout:

```
python3 <this directory>/run_async_save_checks.py saves --binary base=<openmw> --binary change=<openmw> \
    --example_suite <example-suite> --output async_save_checks_output
```

`--check NAME` (repeatable) runs only some checks; `--help` lists them. The logs and screenshots of every check go to
`<output>/<label>/`. Clicks are at positions for the default `--resolution 640x480`.
