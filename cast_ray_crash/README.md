# nearby.castRay crash

Reproduces a crash in `nearby.castRay`: pressing Z casts a short ray from the player with `ignore = nearby.actors`, a
list of objects.

```bash
openmw --data cast_ray_crash/data --content cast_ray_crash.omwscripts
```
