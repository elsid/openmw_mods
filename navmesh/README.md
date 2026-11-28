# Navmesh random points

A test suite for `scripts/integration_tests.py` of an OpenMW checkout, on Morrowind. Once the navmesh around the player
in a new game is generated, finds a random point on it within 4096 units of the player every frame for 300 frames,
checks that every query finds one and places a pillow there, to see where the points land. From the root of an OpenMW
checkout:

```bash
scripts/integration_tests.py --omw <openmw binary> \
    --data '<Morrowind>/Data Files' --ini '<Morrowind>/Morrowind.ini' \
    --data scripts/data/integration_tests/testing_util \
    <openmw_mods>/navmesh
```
