# ui.setCursor with a record reads past the record

In the main menu, calls `ui.setCursor` with a magic effect record. The check of the argument for a cursor reads the
record's userdata as if it held a `shared_ptr`, past its end: AddressSanitizer reports a `heap-buffer-overflow` in
`sol::stack::qualified_checker<std::shared_ptr<LuaUi::CursorData>>::check`. AddressSanitizer sees it only with the Lua
profiler on, which allocates Lua objects with `malloc`; LuaJIT's own allocator, used without it, hides the read. Needs
no game, and in `settings.cfg`:

```
[Lua]
lua profiler = true
```

```bash
openmw --data set_cursor_record_crash/data --content set_cursor_record_crash.omwscripts
```

The log gets `CHECK: ui.setCursor with a magic effect record`, then `OK: ui.setCursor with a magic effect record
returned ...` and openmw quits, unless it crashes.

The same in the console (`luam`), from the main menu or in a game, with the setting above:

```lua
ui.setCursor(core.magic.effects.records.fortifyhealth)
```
