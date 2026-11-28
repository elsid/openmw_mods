# Visit all cells

Teleports the player into every interior cell in turn, one per frame, to a door destination, an ESM4 door or the first
object of the cell, and prints the count. Checks that every cell of the content loads, for Morrowind and ESM4 content.
`setup.mwscript` keeps the player from drowning.

It is written for an older version of the `testing_util` module of OpenMW (`testRunner`, `eventHandlers`), which the
current one no longer has, and does not run as it is.
