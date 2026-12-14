# A settings page with a record as its element reads past the record

In the main menu, registers a settings page whose `element` is a magic effect record instead of a UI element. The
engine reads the page only when the Options window opens: then the check of `element` for a `shared_ptr<Element>`
reads the record's userdata past its end, and AddressSanitizer reports a `heap-buffer-overflow` in
`sol::stack::qualified_checker<std::shared_ptr<LuaUi::Element>>::check`, called from `LuaUi::scriptSettingsPageAt`
and `MWGui::SettingsWindow::onOpen`. This is the same read as with `ui.setCursor` and a record
([`set_cursor_record_crash`](../set_cursor_record_crash)). AddressSanitizer sees it only with the Lua profiler on,
which allocates Lua objects with `malloc`; LuaJIT's own allocator, used without it, hides the read. Needs no game, and
in `settings.cfg`:

```
[Lua]
lua profiler = true
```

```bash
openmw --data settings_page_record_element_crash/data --content settings_page_record_element_crash.omwscripts
```

The log gets `CHECK: registered a settings page with a magic effect record as element, open Options to read it`. Then
click Options in the main menu. An affected engine reports the read and stops there. A fixed one opens the window and
lists the page `RecordAsElement` or rejects it. Lua cannot open the Options window, so this click is manual, or done
with `xdotool` under Xvfb.

The same in the console (`luam`) from the main menu, with the setting above, then a click on Options:

```lua
ui.registerSettingsPage({ key = 'x', l10n = 'Interface', name = 'x', element = core.magic.effects.records.fortifyhealth })
```
