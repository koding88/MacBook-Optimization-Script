/*
 * launcher.c — the program macopt.app starts (Contents/MacOS/macopt). It only
 * opens Terminal on Contents/Resources/macopt.command, which runs the macopt
 * inside the app; Terminal needs no permission for that. It does what a
 * two-line shell script would, but as a program built for both
 * architectures: macOS records an app whose program is a script as an Intel
 * app, and may ask an Apple silicon Mac without Rosetta to install it just
 * to open macopt.
 *
 * Build: clang -arch arm64 -arch x86_64 -mmacosx-version-min=10.15 -O2 \
 *          launcher.c -o launcher
 */
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <mach-o/dyld.h>

#ifndef OPEN_PATH
#define OPEN_PATH "/usr/bin/open"   /* a test by hand can build it with -DOPEN_PATH=... */
#endif

int main(void)
{
    char exe[PATH_MAX], dir[PATH_MAX], cmd[PATH_MAX + 32];
    uint32_t size = sizeof exe;
    char *slash;
    int i;

    /* This program's own path, not argv[0]: .../macopt.app/Contents/MacOS/macopt */
    if (_NSGetExecutablePath(exe, &size) != 0 || realpath(exe, dir) == NULL) {
        fprintf(stderr, "macopt: cannot find macopt.app\n");
        return 1;
    }
    /* Up two levels, to .../macopt.app/Contents */
    for (i = 0; i < 2; i++) {
        slash = strrchr(dir, '/');
        if (slash == NULL || slash == dir) {
            fprintf(stderr, "macopt: cannot find macopt.app\n");
            return 1;
        }
        *slash = '\0';
    }
    snprintf(cmd, sizeof cmd, "%s/Resources/macopt.command", dir);
    execl(OPEN_PATH, "open", "-a", "Terminal", cmd, (char *)NULL);
    perror(OPEN_PATH);
    return 1;
}
