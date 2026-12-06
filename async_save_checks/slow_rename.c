#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* LD_PRELOAD shim for the last step of writing a save, the rename of the temporary file onto *.omwsave, which a
   background save does in a work queue thread: SLOW_RENAME_MS delays it, FAIL_RENAME makes it fail with EACCES.
   Nothing else of the game renames such a file, so only the write of the save file gets slow or fails. */
int rename(const char* oldpath, const char* newpath)
{
    static int (*real)(const char*, const char*);
    if (real == NULL)
        real = (int (*)(const char*, const char*))dlsym(RTLD_NEXT, "rename");
    const size_t size = strlen(newpath);
    if (size > 8 && strcmp(newpath + size - 8, ".omwsave") == 0)
    {
        const char* delay = getenv("SLOW_RENAME_MS");
        if (delay != NULL)
            usleep((useconds_t)atoi(delay) * 1000);
        if (getenv("FAIL_RENAME") != NULL)
        {
            errno = EACCES;
            return -1;
        }
    }
    return real(oldpath, newpath);
}
