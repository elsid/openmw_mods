# Save thumbnail check

Checks the thumbnail of a save against the frame it is scaled from, over window sizes, antialiasing and
post-processing. Uses [example-suite](https://gitlab.com/OpenMW/example-suite) content, no Morrowind data.

For every binary and configuration, `run_save_thumbnail_check.py` starts `openmw` in the Museum of Wonders of the_hub
(`--skip-menu --start`) with only `template.omwgame`, `the_hub.omwaddon` and this mod, and with the navigator, cell
preloading and the physics thread off. The menu script hides the HUD, moves the player to a fixed view, pauses the
world, takes a screenshot (`openmw.debug.takeScreenshot` from a player event handler, which still runs while the world
is paused), saves and quits. The script then reads the thumbnail from the save and prints one line per run: `OK`, or the
checks that failed:

- `frame WxH`: the screenshot does not have the requested window size (a window manager changed it);
- `N GL messages`: `OPENMW_DEBUG_OPENGL=1` logged OpenGL debug messages;
- `PSNR X dB`: the thumbnail is below 42 dB PSNR from the screenshot, cropped to the thumbnail aspect as the engine crops
  it and scaled either with a box filter (bilinear when the crop is smaller than the thumbnail) or as a linear
  `glBlitFramebuffer` samples it, whichever is closer: the engine has done both;
- `no screenshot`, `no save`, `not done`: the run did not get that far (it is killed after 120 s).

Only `data` goes to the VFS; the script writes an `openmw.cfg` and a `settings.cfg` for every run.

## Running

Needs Python 3.10 or newer with `pip install click numpy pillow`, and a clone of example-suite.

```
python3 run_save_thumbnail_check.py run --binary base=<openmw> --binary change=<openmw> \
    --example_suite <example-suite> --output save_thumbnail_check_output
```

`--resolution`, `--antialiasing` and `--post_processing` (repeatable) choose the configurations. The defaults are
1920x1080, 1366x768, 1281x721, 3440x1440, 1080x1920, 801x601 and 400x300, antialiasing 0 and 4, post-processing off.
`--setting CATEGORY:NAME=VALUE` (repeatable) adds a setting to every run, for example
`--setting 'Video:window border=false'`.
Results go to `<output>/results.json`, the files of every run (log, screenshot, save, thumbnail and both reference images) to
`<output>/<window>_aa<antialiasing>_pp<off|on>/<label>/`.

`openmw` runs in the display of the script. A desktop session may change window sizes: GNOME Wayland at 200 % gives an
X11 window an even size. Xvfb keeps them exact, with a screen large enough for every window and the X11 video driver of
SDL:

```
SDL_VIDEODRIVER=x11 xvfb-run -s '-screen 0 3840x2160x24' python3 run_save_thumbnail_check.py run ...
```

A run takes about 12 s with llvmpipe at 1281x721, most of it loading the player model of example-suite.
