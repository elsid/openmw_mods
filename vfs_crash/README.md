# VFS crash

Reproduces a crash in `openmw.vfs`: a global script gets a `vfs.lines` iterator inside a coroutine, lets the coroutine
be collected and then reads the lines, printing its own source.

```bash
openmw --data vfs_crash/data --content vfs_crash.omwscripts
```
