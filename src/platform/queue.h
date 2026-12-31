// SPDX-License-Identifier: MIT
// Byte layouts mirror CCREC and the COBOL event loop.
#pragma once
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>

#define LIMIT 1048576
#define ROWS 1024
#define WIDTH 136
#define MAX_SLOTS 4096
typedef struct {
    char length[7], input[LIMIT], allowed[4], allow[ROWS][WIDTH];
    char denied[4], deny[ROWS][WIDTH], status[2];
    char accepted[3], rejected[3], redacted[3], size[7], output[LIMIT];
} Record;
typedef struct { int type, status, attempts, count; } Event;
typedef struct {
    uint64_t seq, deadline;
    unsigned size, attempts, spans, state;
    unsigned char digest[32];
} Batch;
enum { FREE, PENDING, READY, QUARANTINED, COMPLETE };
struct Counters {
    long accepted, rejected, redacted, retries, downstream, quarantined, refusals;
};
extern struct Counters stats;
extern int slots, occupied;
extern const char *endpoint;
extern char auth[72], bearer[88];
extern Batch *active;
int configure(Record *);
int capacity(void);
bool store(const char *, unsigned, unsigned);
int choose(char *);
bool outcome(int, unsigned, uint64_t);
uint64_t millis(int);
unsigned decimal(const char *, int);
void digits(char *, int, unsigned);
