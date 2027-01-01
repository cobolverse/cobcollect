# Trace receiver acceptance cases

See IMPLEMENTATION.md for exercised paths and gaps in release evidence.

| ID | Stimulus | Required observation |
|---|---|---|
| TC-RECV-001 | File mode, no backend, reviewed labels and one root | 200 {}, one private, parseable OTLP file, no outbound connection |
| TC-RECV-002 | Two services, multiple scopes, child first, uppercase IDs, missing parent elsewhere | Preserve group order and parentage, lowercase IDs, omit empty groups |
| TC-RECV-003 | Zero, nonhex, short and long IDs, self-parent, missing name | 400 alone, mixed batch reports rejectedSpans as exact quoted count and writes only valid entries |
| TC-RECV-004 | Integer tokens and quoted digits at 1, 9007199254740993 and signed BIGINT maximum | Canonical exact strings, zero duration accepted |
| TC-RECV-005 | Zero, negative, overflow, reversed times, fractions and exponent notation | Reject affected spans, no rounding |
| TC-RECV-006 | Kind 0/5/6, status 0/2/3, flags 0/4294967295/4294967296 and symbolic enums | Accept inclusive limits and defaults, reject invalid scalars |
| TC-RECV-007 | Missing or repeated service.name, label lengths 0/1/128/129 bytes | Reject invalid descendants once, empty optional fields omitted |
| TC-RECV-008 | Denied and unlisted names, trailing spaces, canaries in baggage, SQL, events, links, status and unknown fields | Only allowed labels and safe fields survive. No canaries on disk, wire, logs or diagnostics. Deny wins. |
| TC-RECV-009 | {}, empty arrays, zero bytes, malformed UTF-8, duplicate escaped keys, invalid surrogate, wrong shape, extra JSON | Empty exports return 200 without a file. Every malformed body returns 400. |
| TC-RECV-010 | Body bytes 1048576/1048577 by length and chunked, depth 32/33, keys and members 128/129, spans 128/129 | At limit admitted, over limit 413, no partial writes |
| TC-RECV-011 | Missing, duplicate, malformed, wrong bearer, query-string token | 401 with challenge, never forwarded. Only readiness and health permit anonymous GET. |
| TC-RECV-012 | Unknown route, wrong method, gzip, binary input, timeout, conflicting framing, excessive headers and ninth connection | 404, 405, 415, 415, 408 when writable, then transport rejection without storage |
| TC-RECV-013 | Invalid options, URLs, credentials, duplicate worker, symlink, permissions, invalid policy and slot counts 0/1/4096/4097 | Only legal configurations bind. Bad configuration exits 2 without leaking values. |
| TC-RECV-014 | 100 then 101 requests within a second, next window, busy decoder and last free slot | 429 plus Retry-After at each overload, progress resumes as resources free |
| TC-RECV-015 | Disk full, failing sync, shutdown during acceptance | No premature success. Return 503 with Retry-After where possible. Readiness falls. |
| TC-RECV-016 | Kill at temp write, rename, sync, send and completion. Restart with corrupted or mismatched directory. | No acknowledged batch disappears silently. Replay unresolved sends only, preserve corrupt evidence and fail closed. |
| TC-RECV-017 | HTTP 408/429/502/503/504, refusal, timeout and disconnect, then recovery | Exact same bytes, bounded jitter, honor seconds and HTTP-date, persist deadlines across restart |
| TC-RECV-018 | Eighth failed attempt, 400, 500, redirect, bad TLS, invalid 200, compressed response, 65537-byte response | Quarantine without automatic retry, no token leakage, later eligible batch progresses |
| TC-RECV-019 | 200 full, partial or warning, valid response at 65536 bytes | Reclaim once, count rejections accurately, no retry of recorded outcomes |
| TC-RECV-020 | Fill queue in each mode, archive file or restore exporter, inspect /metrics, signal stop twice | Capacity honored, monotonic totals, readiness recovers, orderly exit within budget |
| TC-RECV-021 | Export synthetic COBOL, Java and Python spans through an official OTLP JSON exporter and into an official collector and Cobserve separately | Independent decoding, trace linkage and persisted timestamps agree. Record tooling revisions. |
| TC-RECV-022 | Sustained outage and recovery under a fixed offered load, with bounded and oversized inputs | Measure RAM, CPU, refusal count, disk, throughput and recovery time. Reconcile sent, admitted, refused, pending and quarantined counts. |
| TC-RECV-023 | Fuzz token boundaries and skipped subtrees with replayable seeds and instrumented native adapters | No crash, overrun or stale output. Capture minimized failures. |
| TC-RECV-024 | Call filter repeatedly at count and buffer boundaries with invalid arguments after valid data | All outputs reset, no inactive rows accessed, documented 88-level conditions |
| TC-RECV-025 | 503 with HTML then 200 with {} | Retry once and reclaim the slot |

## Properties

Generate at least 5,000 replayable cases. Reordering object keys must preserve projected values. Filtering an already filtered export with the same policy must preserve its semantic content. For structurally valid batches, accepted plus rejected equals the input count. Replacing one unlisted label with another valid unlisted label cannot change output. Compare exact decimal strings to an independent arbitrary-precision oracle. Keep mutation at least 95%, line coverage at least 90%, and warnings fatal.

For the Java and Python case use an official Collector to bridge protobuf to OTLP/HTTP JSON if needed. Supply authenticated headers in the private environment. Use manual SDK context propagation in COBOL and matching allowlists at both receiver and store.
