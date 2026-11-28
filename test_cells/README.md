# Visit all cells

A test suite for `scripts/integration_tests.py` of an OpenMW checkout. Teleports the player into every interior cell in
turn, to the destination of a door, of an ESM4 door or to the first object of the cell, and checks that the player
arrives there; a failure lists the cells it missed. The suite loads `Morrowind.esm`; for other content, change the
`content` lines of `openmw.cfg`. From the root of an OpenMW checkout:

```bash
scripts/integration_tests.py --omw <openmw binary> \
    --data '<Morrowind>/Data Files' --ini '<Morrowind>/Morrowind.ini' \
    --data scripts/data/integration_tests/testing_util \
    <openmw_mods>/test_cells
```
