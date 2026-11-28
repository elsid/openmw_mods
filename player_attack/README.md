# Player attack

Makes the player fight: gives a dagger, raises speed, strength and agility, equips the dagger, then walks along navmesh
paths to the nearest living actor and attacks it, printing the damage dealt, until no living actor is near. Restores the
attributes at the end. Needs Morrowind for the dagger.

```bash
openmw --data player_attack/data --content player_attack.omwscripts
```
