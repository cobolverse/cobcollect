// SPDX-License-Identifier: MIT
// Linux durability primitives. A synced pending slot reserves the sequence.
// All journal files are private. No credential enters the snapshot.
#define _GNU_SOURCE
#include "queue.h"
#include <curl/curl.h>
#include <openssl/crypto.h>
#include <openssl/sha.h>
#include <openssl/rand.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

struct Counters stats;
int slots, occupied;
const char *endpoint;
char auth[72], bearer[88];
Batch *active;
static int dir, meta;
static bool fault;
static uint64_t due[MAX_SLOTS];
static struct Journal {
    uint64_t next;
    unsigned char binding[32];
    Batch items[MAX_SLOTS];
    unsigned char digest[32];
} journal;

uint64_t millis(int clock) {
    struct timespec t;
    clock_gettime(clock, &t);
    return t.tv_sec * UINT64_C(1000) + t.tv_nsec / 1000000;
}

unsigned decimal(const char *p, int len) {
    unsigned v = 0;
    while (len--) v = v * 10 + *p++ - '0';
    return v;
}

void digits(char *p, int len, unsigned v) {
    while (len) {
        p[--len] = '0' + v % 10;
        v /= 10;
    }
}

static int secure_open(const char *path, bool directory) {
    char buf[PATH_MAX], *part, *rest = buf;
    if (!path || *path != '/' || strlen(path) >= sizeof buf) return -1;
    strcpy(buf, path + 1);
    int fd = open("/", O_DIRECTORY | O_RDONLY);
    while ((part = strsep(&rest, "/"))) {
        if (!*part && rest) continue;
        int next = openat(fd, part, O_RDONLY | O_NOFOLLOW | O_NONBLOCK |
                          ((rest || directory) ? O_DIRECTORY : 0));
        close(fd);
        if (next < 0) return -1;
        fd = next;
    }
    return fd;
}

static bool private_fd(int fd, bool directory) {
    struct stat s;
    if (fstat(fd, &s) || s.st_uid != geteuid()) return false;
    if (directory) return S_ISDIR(s.st_mode) && (s.st_mode & 07777) == 0700;
    return S_ISREG(s.st_mode) && !(s.st_mode & 077) && s.st_nlink == 1;
}

static bool credential(const char *path, char *to) {
    int fd = secure_open(path, false);
    if (fd < 0) return false;
    char buf[67] = {0};
    int n = private_fd(fd, false) ? read(fd, buf, 66) : -1;
    close(fd);
    if ((n != 64 && !(n == 65 && buf[64] == '\n')) ||
        strspn(buf, "0123456789abcdef") != 64) return false;
    memcpy(to, buf, 64);
    OPENSSL_cleanse(buf, sizeof buf);
    return true;
}

static bool policy(const char *path, char *count, char rows[][WIDTH]) {
    memset(rows, ' ', ROWS * WIDTH);
    digits(count, 4, 0);
    if (!path) return true;
    int fd = secure_open(path, false);
    struct stat s;
    if (fd < 0 || fstat(fd, &s) || !S_ISREG(s.st_mode) ||
        s.st_size > ROWS * (WIDTH + 1)) return false;
    FILE *f = fdopen(fd, "r");
    if (!f) return false;
    char line[WIDTH+2];
    int n = 0;
    while (fgets(line, sizeof line, f)) {
        size_t len = strlen(line);
        if (n >= ROWS || !len || line[--len] != '\n') return false;
        line[len] = 0;
        char *key = strchr(line, '=');
        if (!key || !*++key || strlen(key) > 128 ||
            (strncmp(line, "service=", 8) && strncmp(line, "span=", 5) &&
             strncmp(line, "scope=", 6) && strncmp(line, "version=", 8))) return false;
        for (; *key; key++) if (!strchr(
            "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_.:/-",
            *key)) return false;
        memcpy(rows[n], line, len);
        for (int i=0; i<n; i++) if (!memcmp(rows[i], rows[n], WIDTH)) return false;
        n++;
    }
    digits(count, 4, n);
    return !ferror(f) && !fclose(f);
}

static bool destination(const char *url) {
    if (!url || strlen(url) > 2048 || strpbrk(url, "@?#\\ \r\n\t")) return false;
    CURLU *u = curl_url();
    char *scheme = NULL, *host = NULL, *path = NULL, *port = NULL;
    bool valid = u && !curl_url_set(u, CURLUPART_URL, url, CURLU_DISALLOW_USER) &&
        !curl_url_get(u,CURLUPART_SCHEME,&scheme,0) &&
        !curl_url_get(u,CURLUPART_HOST,&host,0) &&
        !curl_url_get(u,CURLUPART_PATH,&path,0) &&
        !curl_url_get(u,CURLUPART_PORT,&port,CURLU_DEFAULT_PORT) &&
        strlen(path) >= 10 && !strcmp(path + strlen(path) - 10,"/v1/traces") &&
        atoi(port) > 0 && (!strcmp(scheme, "https") ||
        (!strncmp(url, "http://127.0.0.1", 16) &&
         (url[16] == '/' || url[16] == ':') && !strcmp(host, "127.0.0.1") &&
         atoi(port) != 4318));
    curl_url_cleanup(u);
    curl_free(host); curl_free(path); curl_free(port); curl_free(scheme);
    return valid;
}

static void filename(char *name, uint64_t seq) {
    snprintf(name, 32, "%020llu.json", (unsigned long long)seq);
}

static bool atomic_put(int parent, const char *name, const void *data, size_t n, bool replace) {
    int fd = openat(meta, "pending", O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW, 0600);
    if (fd < 0) return false;
    bool ok = write(fd, data, n) == (ssize_t)n && !fsync(fd);
    return !close(fd) && ok &&
        !renameat2(meta, "pending", parent, name, replace ? 0 : RENAME_NOREPLACE) &&
        !fsync(parent) && (parent == meta || !fsync(meta));
}

static bool snapshot(void) {
    SHA256((void *)&journal, offsetof(struct Journal, digest), journal.digest);
    if (atomic_put(meta, "journal", &journal, sizeof journal, true)) return true;
    fault = true;
    return false;
}

static int read_exact(int parent, const char *name, void *buf, size_t len) {
    int fd = openat(parent, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return errno == ENOENT ? 0 : -1;
    struct stat s;
    bool ok = private_fd(fd,false) && !fstat(fd,&s) && (s.st_mode & 07777)==0600 &&
              (size_t)s.st_size == len && read(fd,buf,len) == (ssize_t)len;
    close(fd);
    return ok ? 1 : -1;
}

static int load(Batch *b, char *buf) {
    char name[32];
    unsigned char hash[32];
    filename(name,b->seq);
    if (b->size > LIMIT) return -1;
    int result = read_exact(dir,name,buf,b->size);
    if (result != 1) return result;
    SHA256((void *)buf,b->size,hash);
    return memcmp(hash,b->digest,32) ? -1 : 1;
}

static bool retire(Batch *b) {
    char name[32];
    filename(name,b->seq);
    if ((unlinkat(dir,name,0) && errno != ENOENT) || fsync(dir)) return false;
    b->state = FREE;
    return true;
}

// Check both directory inventories before removing anything. read_exact()
// already verifies each named record. A count mismatch means something is
// present outside the journal, or changed while we were inspecting it.
static bool inventory(int parent, bool metadata, unsigned expected) {
    int fd = openat(parent, ".", O_RDONLY | O_DIRECTORY);
    if (fd < 0) return false;
    DIR *directory = fdopendir(fd);
    if (!directory) {
        close(fd);
        return false;
    }
    unsigned count = 0;
    struct dirent *entry;
    errno = 0;
    while ((entry = readdir(directory))) {
        const char *name = entry->d_name;
        if (!strcmp(name, ".") || !strcmp(name, "..")) continue;
        if (!metadata && !strcmp(name, ".cc")) continue;
        ++count;
    }
    bool ok = !errno && count == expected;
    return !closedir(directory) && ok;
}

// The temporary path is shared by snapshot and payload writes. Accept a
// complete journal for this configuration, or the exact bytes of the one
// reserved but still unpublished batch. Preserve partial writes for review.
static int pending_kind(const unsigned char *binding, const Batch *reserved,
                        char *buf) {
    unsigned char hash[32];
    _Static_assert(sizeof journal <= LIMIT, "journal exceeds recovery buffer");
    int result = read_exact(meta, "pending", buf, sizeof journal);
    if (result == 0) return 0;
    if (result == 1) {
        uint64_t next;
        memcpy(&next, buf, sizeof next);
        SHA256((void *)buf, offsetof(struct Journal, digest), hash);
        if (!memcmp(hash, buf + offsetof(struct Journal, digest), sizeof hash) &&
            !memcmp(binding, buf + offsetof(struct Journal, binding), sizeof hash) &&
            (next == journal.next || (journal.next < UINT64_MAX && next == journal.next + 1)))
            return 1;
    }
    if (reserved && read_exact(meta, "pending", buf, reserved->size) == 1) {
        SHA256((void *)buf, reserved->size, hash);
        if (!memcmp(hash, reserved->digest, sizeof hash)) return 1;
    }
    return -1;
}

static bool recover(const unsigned char *binding, char *buf) {
    int got = read_exact(meta, "journal", &journal, sizeof journal);
    if (got < 0) return false;
    if (got) {
        unsigned char hash[32];
        SHA256((void *)&journal, offsetof(struct Journal, digest), hash);
        if (!journal.next || memcmp(hash, journal.digest, sizeof hash)) return false;
    } else journal.next = 1;

    uint64_t now = millis(CLOCK_REALTIME);
    bool changed = memcmp(journal.binding, binding, sizeof journal.binding);
    unsigned records = 0;
    Batch *reserved = NULL;
    for (int i = 0; i < MAX_SLOTS; ++i) {
        Batch *b = &journal.items[i];
        if (!b->state) continue;
        if (b->state > COMPLETE || !b->seq || b->seq >= journal.next ||
            !b->size || !b->spans || b->spans > 128 || b->attempts > 8) return false;
        for (int j = 0; j < i; ++j) {
            if (journal.items[j].state && journal.items[j].seq == b->seq) return false;
        }
        int present = load(b, buf);
        if (present < 0) return false;
        records += present;
        if (b->state == COMPLETE) continue;
        if (!present) {
            if (b->state == PENDING) {
                if (reserved || changed) return false;
                reserved = b;
            } else if ((changed || endpoint) && b->state != QUARANTINED) return false;
            b->state = FREE;
            continue;
        }
        if (changed || ++occupied > slots) return false;
        if (b->state == PENDING) b->state = READY;
        if (b->attempts >= 8) b->state = QUARANTINED;
        if (b->state == QUARANTINED) stats.quarantined++;
        if (b->deadline > now)
            due[i] = millis(CLOCK_MONOTONIC) + (b->deadline - now);
    }
    int pending = pending_kind(binding, reserved, buf);
    if (pending < 0 || !inventory(meta, true, got + pending) ||
        !inventory(dir, false, records)) return false;

    // Recovery has passed its read-only phase. A completion was persisted
    // before removal, so replaying this cleanup after another crash is safe.
    if (pending && (unlinkat(meta, "pending", 0) || fsync(meta))) return false;
    for (int i = 0; i < MAX_SLOTS; ++i) {
        Batch *b = &journal.items[i];
        if (b->state == COMPLETE && !retire(b)) return false;
    }
    memcpy(journal.binding, binding, sizeof journal.binding);
    return snapshot();
}

int configure(Record *r) {
    const char *keys[] = {"MODE","DIRECTORY","SLOTS","ALLOW_FILE","DENY_FILE",
                          "TOKEN_FILE","EXPORT_TOKEN_FILE","ENDPOINT",NULL};
    for (char **e = environ; *e; ++e) if (!strncmp(*e,"COBCOLLECT_",11)) {
        int i = 0;
        for (; keys[i]; i++) {
            size_t n = strlen(keys[i]);
            if (!strncmp(*e+11, keys[i], n) && (*e)[11+n]=='=') break;
        }
        if (!keys[i]) return -2;
    }
    const char *mode = getenv("COBCOLLECT_MODE");
    const char *limit = getenv("COBCOLLECT_SLOTS");
    const char *token = getenv("COBCOLLECT_EXPORT_TOKEN_FILE");
    endpoint = getenv("COBCOLLECT_ENDPOINT");
    strcpy(auth,"Bearer ");
    strcpy(bearer,"Authorization: Bearer ");
    if (!mode || (limit && (strlen(limit)>4 || strspn(limit,"0123456789")!=strlen(limit))) ||
        (slots = limit ? atoi(limit) : 256) < 1 || slots > MAX_SLOTS ||
        !credential(getenv("COBCOLLECT_TOKEN_FILE"),auth+7) ||
        !policy(getenv("COBCOLLECT_ALLOW_FILE"),r->allowed,r->allow) ||
        !policy(getenv("COBCOLLECT_DENY_FILE"),r->denied,r->deny)) return -2;
    if (!strcmp(mode,"forward")) {
        if (!destination(endpoint) || !credential(token,bearer+22) ||
            !CRYPTO_memcmp(auth+7,bearer+22,64)) return -2;
    } else if (strcmp(mode,"file") || token || endpoint) return -2;
    umask(077);
    dir = secure_open(getenv("COBCOLLECT_DIRECTORY"),true);
    if (!private_fd(dir,true) || flock(dir,LOCK_EX|LOCK_NB)) return -2;
    if (mkdirat(dir,".cc",0700) && errno != EEXIST) return -1;
    meta = openat(dir,".cc",O_DIRECTORY|O_NOFOLLOW|O_RDONLY);
    if (!private_fd(meta,true) || fsync(dir)) return -1;
    unsigned char bindings[96], digest[32];
    const char *dest = endpoint ? endpoint : "file";
    SHA256((void *)dest,strlen(dest),bindings);
    SHA256((void *)r->allow,sizeof r->allow,bindings+32);
    SHA256((void *)r->deny,sizeof r->deny,bindings+64);
    SHA256(bindings,sizeof bindings,digest);
    return recover(digest,r->output) ? 0 : -1;
}

int capacity(void) {
    if (fault || !private_fd(dir, true) || !private_fd(meta, true) ||
        faccessat(dir, ".", W_OK, 0) || faccessat(meta, ".", W_OK, 0)) return 503;
    if (!endpoint && occupied) {
        bool removed = false;
        for (int i=0; i<MAX_SLOTS; i++) {
            Batch *b = &journal.items[i];
            if (b->state == FREE) continue;
            char name[32];
            filename(name,b->seq);
            struct stat st;
            if (!fstatat(dir,name,&st,AT_SYMLINK_NOFOLLOW)) {
                if (!S_ISREG(st.st_mode) || st.st_uid!=geteuid() ||
                    (st.st_mode & 07777)!=0600 || st.st_size != b->size) return 503;
                continue;
            }
            if (errno != ENOENT) return 503;
            b->state = FREE;
            occupied--;
            removed = true;
        }
        if (removed && !snapshot()) return 503;
    }
    return occupied < slots ? 200 : 429;
}

bool store(const char *data, unsigned len, unsigned spans) {
    if (journal.next == UINT64_MAX) return false;
    int i=0;
    while (i < MAX_SLOTS && journal.items[i].state) ++i;
    if (i == MAX_SLOTS) return false;
    Batch *b = &journal.items[i];
    *b = (Batch){.seq=journal.next++,.state=PENDING,.size=len,.spans=spans};
    due[i] = 0;
    SHA256((void *)data,len,b->digest);
    char name[32];
    filename(name,b->seq);
    if (!snapshot() || !atomic_put(dir,name,data,len,false)) {
        fault = true;
        return false;
    }
    occupied++;
    b->state = READY;
    return snapshot();
}

int choose(char *payload) {
    if (!endpoint || active || fault || !occupied) return 0;
    uint64_t now = millis(CLOCK_MONOTONIC);
    for (int i=0; i<MAX_SLOTS; ++i) {
        Batch *b = &journal.items[i];
        if (b->state == READY && due[i] <= now &&
            (!active || b->seq < active->seq)) active = b;
    }
    if (!active) return 0;
    active->attempts++;
    return load(active,payload) == 1 && snapshot() ? 1 : -1;
}

bool outcome(int event, unsigned rejected, uint64_t wait) {
    Batch *b = active;
    active = NULL;
    if (event == 3) {
        stats.downstream += rejected;
        b->state = COMPLETE;
        occupied--;
        return snapshot() && retire(b) && snapshot();
    }
    if (event == 4) {
        unsigned random;
        if (RAND_bytes((void *)&random,sizeof random)!=1) return false;
        unsigned ms = b->attempts >= 7 ? 60000 : (1000u << (b->attempts - 1));
        ms = ms/2 + random % (ms/2+1);
        if (wait < ms) wait = ms;
        b->deadline = millis(CLOCK_REALTIME) + wait;
        due[b-journal.items] = millis(CLOCK_MONOTONIC) + wait;
        stats.retries++;
    } else {
        b->state = QUARANTINED;
        stats.quarantined++;
    }
    return snapshot();
}
