# openmw_mods

Small [OpenMW](https://gitlab.com/OpenMW/openmw) mods for testing the engine: benchmarks, crash reproducers and
helpers for scripted runs.

Every directory is one mod with a `README.md` on what it does and how to run it. Only its `data` directory is meant
for the OpenMW VFS (`--data <mod>/data`); everything else next to it, run and analysis scripts, `--script-run` console
scripts and configuration files, is not loaded by OpenMW.

| Mod | Purpose |
|---|---|
| [`cross_cell_border`](cross_cell_border) | benchmark: moving over many exterior cells |
| [`cross_cell_border_with_pause`](cross_cell_border_with_pause) | benchmark: the same with still phases around |
| [`issue_7610`](issue_7610) | benchmark: object paging blacklist (issue 7610) |
| [`issue_9401`](issue_9401) | benchmark: Tamriel Rebuilt frame rate (issue 9401) |
| [`save_benchmark`](save_benchmark) | benchmark: saving a game, on example-suite content |
| [`save_benchmark_real`](save_benchmark_real) | benchmark: saving a game loaded from a real save |
| [`save_thumbnail_check`](save_thumbnail_check) | test: save thumbnail against its frame over window sizes, antialiasing, post-processing |
| [`bench_lua`](bench_lua) | benchmark: Lua and Lua API calls |
| [`lua_profiler`](lua_profiler) | fixed Lua workload for the Lua profiler |
| [`navmesh`](navmesh) | navmesh queries every frame |
| [`cast_ray_crash`](cast_ray_crash) | crash reproducer: `nearby.castRay` |
| [`delete_game_crash`](delete_game_crash) | crash reproducer: `menu.deleteGame` |
| [`save_without_game_crash`](save_without_game_crash) | crash test: `menu.saveGame` without a game |
| [`ui_mode_without_game_crash`](ui_mode_without_game_crash) | crash reproducer: Interface UI mode without a game |
| [`stale_record_crash`](stale_record_crash) | crash reproducer: a record kept by a menu script across games |
| [`failed_load_pause`](failed_load_pause) | reproducer: a new game after a failed load stays paused |
| [`load_while_teleporting_crash`](load_while_teleporting_crash) | crash reproducer: loading a game while teleporting |
| [`vfs_asan_error`](vfs_asan_error) | AddressSanitizer error reproducer: `openmw.vfs` |
| [`vfs_crash`](vfs_crash) | crash reproducer: `openmw.vfs` |
| [`test_cells`](test_cells) | test: load every interior cell |
| [`lua_api_probe`](lua_api_probe) | test: Lua API calls in chosen game states, and the names each script context can reach |
| [`async_save_checks`](async_save_checks) | test: background saves, the quick save key and failed save writes |
| [`limit_frames`](limit_frames) | helper: quit after 10000 frames |
| [`limit_simulation_time`](limit_simulation_time) | helper: quit after 30 seconds of game time |
| [`quit`](quit) | helper: quit from the main menu |
| [`look_down`](look_down) | helper: point the camera down |
| [`attack`](attack) | manual check: the player attacks over and over |
| [`player_attack`](player_attack) | manual check: the player fights the nearest actors |
| [`test_lua`](test_lua) | scratch mod for Lua engine handlers |
