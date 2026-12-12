# First-person depth clear check

Checks that first-person arms and weapons are drawn with every value of `[Video] antialiasing`. Needs Morrowind data:
the player of example-suite has no first-person body.

With `antialiasing = 1`, OpenMW 0.48 and newer give the first-person framebuffer of the post-processor a depth
renderbuffer with 1 sample and a color attachment without samples. Mesa and NVIDIA both allocate the renderbuffer with
2 samples. Mesa on Intel then reports the framebuffer incomplete: `DepthClearCallback` fails to clear it and every
first-person draw fails, so the arms and the weapon are not drawn. NVIDIA accepts the mixed sample counts
(`GL_NV_framebuffer_mixed_samples`) and draws them.

For every binary and antialiasing value, `run_first_person_depth_clear_check.py` starts a new game in a cell
(`--skip-menu --start`) with `Morrowind.esm` and this mod, fallback values imported from `Morrowind.ini` with
`openmw-iniimporter`, and with the navigator, cell preloading and the physics thread off. The menu script hides the
HUD; the player script disables the controls, switches to first person and readies the fists; the world is paused, a
screenshot is taken (`openmw.debug.takeScreenshot` from a player event handler, which still runs while the world is
paused) and the game quits. The script prints one line per run with the stance and camera mode the player had, the
PSNR of the screenshot from the one with antialiasing 0 of the same binary, and `OK` or what failed:

- `N GL messages`: `OPENMW_DEBUG_OPENGL=1` logged OpenGL debug messages;
- `no screenshot`, `not done`: the run did not get that far (it is killed after 120 s).

The scene differs a little between runs (most pixels change even with the same settings), so the PSNR only tells
frames without the fists apart: in 30 runs in the default cell they were 35.6 and 35.8 dB from the frame with
antialiasing 0, frames with the fists 39.3 to 57.4 dB.

Only `data` goes to the VFS; the script writes an `openmw.cfg` and a `settings.cfg` for every run.

## Running

Needs Python 3.10 or newer with `pip install click numpy pillow`, a Morrowind installation and `openmw-iniimporter`.

```
python3 run_first_person_depth_clear_check.py --binary base=<openmw> --binary change=<openmw> \
    --morrowind <Morrowind> --iniimporter <openmw-iniimporter> --output first_person_depth_clear_check_output
```

`--morrowind` is the directory with `Morrowind.ini` and `Data Files`. `--antialiasing` (repeatable, the first value has
to be 0) chooses the values, 0, 1, 2 and 4 by default; `--resolution` the window size, 1280x720 by default; `--cell`
the cell, `Seyda Neen, Arrille's Tradehouse` by default (the player stands facing a door; a start in `Seyda Neen,
Census and Excise Office` puts the player outside the room's geometry, falling). Results go to `<output>/results.json`,
the files of every run (log, screenshot as `frame.png`) to `<output>/<label>/aa<antialiasing>/`.

`openmw` runs in the display of the script. A run takes about 7 s.
