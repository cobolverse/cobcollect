# Trace receiver implementation

COBCOLLECT dispatches filter and exporter outcomes. CCFILTER owns a bounded iterative JSON index and field projection. CCTS validates decimal timestamps. The native adapter uses libmicrohttpd, libcurl and OpenSSL for HTTP, digests, randomness and fixed-length credential comparison. It also owns mode parsing, counters and storage state. The codec sits in its own component to isolate its bounded native indexes from the portable mutation and cobcov target.

## Verification scope

- TC-RECV-001 through 014 and 020 have loopback examples in receiver.py and boundaries.py. They cover ordering, limits including chunked bodies, policy precedence, exact IDs and nanoseconds, ignored payloads, authentication, slot pressure and restart. The transport library handles framing, header memory, connection caps and inactivity timeout. A timed-out connection can close before a status is writable. A complete adversarial transport matrix is pending.
- TC-RECV-015 and 016 exercise failed exclusive creation, permission drift, crash recovery, policy checks, changed or unidentified temporary bytes, unexpected inventory and tampering. The queue probe interrupted all 14 sync barriers with abrupt exit and simulated ENOSPC. Each case reopened twice. Real power-loss behavior and physical disk exhaustion remain unverified.
- TC-RECV-017 through 019 and 025 include an HTML 503 with Retry-After, restart before retry, identical bytes, full and partial responses, invalid counts, 400 quarantine and a 64 KiB success. The complete status, TLS, timeout and eighth-attempt fault matrix remains pending.
- TC-RECV-021 provides an opt-in driver for independent JSON exports. Its full three-language and official collector path has not been established by this repository's tests.
- TC-RECV-022 records five offers during an outage and reconciles all accepted spans. Sustained throughput, memory and filesystem benchmarks remain pending.
- TC-RECV-023 and 024 cover seeded structural mutations, idempotence, order independence, exact integer comparison, skip trees and repeated bad record sizes in a bounds-checked COBOL executable. Native sanitizer fuzzing remains a separate release check.

The CCTS mutation run killed 38 of 39 viable mutants (97.4 percent). Eight did not compile. The surviving literal changes a temporary destination extent before its last byte is overwritten. It remains counted. cobcov measured 19 of 21 CCTS lines (90.5 percent). Neither score measures native or whole-process coverage.

## Operational limits

The serialized decoder and transfer reactor share one process. Long sync operations stall the reactor. SIGTERM and SIGINT preserve durable work and cancel outstanding HTTP operations. A caller losing its reply can retry and produce duplicates. One private spool belongs to one worker on one host architecture. Keep the private metadata directory untouched. An I/O error can require operator review and restart.
