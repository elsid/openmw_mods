# VFS AddressSanitizer error

Reproduces an AddressSanitizer error in `openmw.vfs`: from the main menu, starts a new game, reads the lines of a file
from the VFS in a global script, starts another new game and quits. Run it with an ASan build.

```bash
openmw --data vfs_asan_error/data --content vfs_asan_error.omwscripts
```
