# A new game over the death question keeps the question's flag

Starts a new game, saves it and kills the player (a global script asks the player script, the only one allowed to
set the player's health): the death shows the question whether to load the last save. Without
answering it, starts another new game and kills the player again, now with no save of this game. That death should
show the main menu and stop the world; with the flag of the first question left set it shows nothing and the world
keeps running. Needs game content that can start a new game. The save it makes is deleted at the end.

```bash
openmw --data death_question_flag/data --content death_question_flag.omwscripts
```

The log gets `CHECK: first death with a save ...`, then a line starting with `OK:` when the second death shows the
main menu and the world stops, one starting with `FAIL:` otherwise, and openmw quits.

The same in the console, one line at a time, starting in a game:

1. `luam`, then `menu.saveGame('death question')`;
2. `luap`, then `types.Actor.stats.dynamic.health(self).current = 0`: the question appears after the death
   animation;
3. `luam`, then `menu.newGame({ bypass = true })`;
4. `luap`, then `types.Actor.stats.dynamic.health(self).current = 0` again: no main menu appears and the world goes
   on.
