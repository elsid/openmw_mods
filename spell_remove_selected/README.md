# Removing the selected spell with spells:remove leaves it selected

Starts a new game; the player script adds the first spell of the content (of the type Spell), selects it and removes
it with `types.Actor.spells(self):remove`, a few frames apart. The spell stays selected and can still be cast; the
mwscript `RemoveSpell` unselects it. Needs game content with a spell that can start a new game.

```bash
openmw --data spell_remove_selected/data --content spell_remove_selected.omwscripts
```

The log gets a line starting with `OK:` when the removed spell is no longer selected, one starting with `FAIL:` when it
still is, and openmw quits.

The same in the console, in a game with `Morrowind.esm`: `luap`, then one line at a time

```lua
types.Actor.spells(self):add('hearth heal')
types.Actor.setSelectedSpell(self, 'hearth heal')
types.Actor.spells(self):remove('hearth heal')
types.Actor.getSelectedSpell(self)
```

The last line prints the removed spell, and the magic window still shows it selected.
