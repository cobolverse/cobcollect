// SPDX-License-Identifier: MIT
// TC-RECV-015 / TC-RECV-016. Only this test executable wraps fsync.
// The real queue object is linked unchanged. Do not initiate an export.
#include "queue.h"
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int syncs, stop_at;
static Record record;
static const char body[] = "{\"resourceSpans\":[]}";
extern int __real_fsync(int fd);

int __wrap_fsync(int fd) {
    if (++syncs == stop_at) _exit(79);  // abrupt loss before the barrier
    if (syncs == -stop_at) {
        errno = ENOSPC;
        return -1;
    }
    return __real_fsync(fd);
}

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    if (configure(&record)) return 1;
    if (!strcmp(argv[1], "inspect")) {
        printf("%d\n", occupied);
        return 0;
    }
    syncs = 0;
    stop_at = atoi(argv[1]);
    if (!store(body, sizeof body - 1, 1)) return 3;
    if (choose(record.output) != 1 || memcmp(body, record.output, sizeof body - 1)) return 4;
    if (!outcome(3, 0, 0)) return 5;
    printf("%d\n", syncs);
    return 0;
}
