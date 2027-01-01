---
id: trace-receiver
title: Collect and durably hand off a bounded subset of OTLP JSON traces
status: implemented
owner: "@iladin"
approved_by: "@iladin"
interfaces: [cobcollect, traces-http, trace-files, CCFILTER]
---

# Receive, filter and hand off traces

A batch job should finish after its spans are safely on local disk, even during a backend outage. Operators need an explicit acceptance boundary, a replay policy and a way to keep payload data out of the queue. This Linux proposal covers one collector instance with one destination.

## Start and stop

Run `build/cobcollect` without arguments. Read the following environment once at startup. Reject unknown `COBCOLLECT_` options, invalid values and unexpected arguments. Exit 2 before binding for bad configuration, 1 for runtime failures and 0 on orderly termination. Write one diagnostic JSON object per line on stderr, with fixed event code, operation, numeric counts and time only. Never include input, IDs, headers, config values, paths or error bodies.

| Variable after COBCOLLECT_ | Meaning |
|---|---|
| MODE | Required, `file` or `forward` |
| DIRECTORY | Required absolute path to an existing private local directory, mode 0700, owned by the worker, no symlinks. Exclusive lock. Dedicate it to one mode, filtering policy and destination. Refuse reuse with a different configuration while records exist. |
| TOKEN_FILE | Required private regular file containing exactly 64 lowercase hex digits with optional final LF. Provision 32 random bytes. No group or other permissions. |
| ALLOW_FILE, DENY_FILE | Optional absolute policy paths. Omitted means empty. An unreadable or malformed configured file is fatal. |
| ENDPOINT, EXPORT_TOKEN_FILE | Both required only in forward mode, forbidden in file mode. Full URL ending in `/v1/traces`, no userinfo, query, fragment, redirects or proxy environment. Use verified HTTPS, or HTTP to literal 127.0.0.1 on a different port in an isolated development namespace. Distinct export secret under the same file rules. Never relay the caller's header. |
| SLOTS | Decimal 1..4096, default 256. One slot per batch including in-flight and quarantined batches. |

Bind HTTP/1.1 on 127.0.0.1:4318, reachable only in a trusted private namespace. For Compose, share that namespace with the example job and the Cobserve ingestion worker at 127.0.0.1:4320. Require an authenticated TLS boundary for remote traffic. Disable caching. No public listener or CORS. Accept up to eight open connections, one active decode and one independent export. Close excess connections before parsing. Limit headers to 16 KiB and request time to 5 s. Reject ambiguous framing and duplicate authorization. Close on framing errors, timeout or early rejection.

On SIGTERM/SIGINT stop accepting new work, fail readiness, allow up to 5 s for active work, then close. Keep committed unsent records. Return no success before commit.

## Receiver contract

Apply [OTLP/HTTP JSON](https://opentelemetry.io/docs/specs/otlp/#otlphttp) and the [trace service messages](https://github.com/open-telemetry/opentelemetry-proto/blob/main/opentelemetry/proto/collector/trace/v1/trace_service.proto) within the limits below. This is a filtered subset. No full protocol conformance is claimed.

1. Require a single Authorization Bearer credential matching TOKEN_FILE for every path except GET /healthz and GET /readyz. Compare fixed-length bytes with a library constant-time primitive. Reject missing, invalid or repeated credentials with 401 and a Bearer challenge. Unknown routes return 404, wrong method 405 with Allow.
2. Admit at most 100 authenticated POST requests per fixed one-second monotonic window starting at listen time. Excess returns 429. Accept POST /v1/traces with application/json (optional UTF-8 charset), no compression or identity only. Reject other media and encodings with 415 before decoding. Limit both declared and streamed body to 1,048,576 bytes. Return 413 on overflow, 408 on request timeout if still writable.
3. Require one complete UTF-8 JSON object. Reject malformed escapes, duplicate decoded keys, invalid Unicode, wrong container types and trailing data with 400. Cap nesting at 32 containers, 128 members per object, 128 UTF-8 bytes per key and 128 total spans across all groups, else 413. Apply structural limits even when skipping unknown fields. Ignore unknown message fields. Match only lowerCamelCase names. An empty object or valid envelope with zero spans succeeds without writing. Empty HTTP body fails with 400.
4. Traverse resourceSpans, scopeSpans and spans in input order. Absent arrays mean empty. Each entry must be an object. Validate required span fields per the table. Invalid values reject that span. A resource or scope with invalid labels rejects all its descendant spans. Count each rejected span once. Missing ancestors from another request are valid.
5. Rebuild a compact JSON export request from admitted fields only. Preserve nonempty group order and omit empty groups. Do not retain or relay any other attributes, traceState, status messages, events, links, schema URLs, raw bytes or baggage. Redaction is part of the configured projection. It does not count as rejecting a span.

| Field | Input rule and canonical output |
|---|---|
| resource.attributes | Ignore unrelated resource attributes. Require exactly one key `service.name` with a stringValue of 1..128 decoded UTF-8 bytes per nonempty resource. Retain just this pair. |
| scope.name, scope.version | Optional strings, each at most 128 decoded UTF-8 bytes. Omit empty fields. |
| span.name | Required string, 1..128 decoded UTF-8 bytes. |
| traceId, spanId | Required nonzero 32 and 16 hex digits respectively. Accept either case, output lowercase. |
| parentSpanId | Absent or empty for a root, omitted on output. Otherwise a nonzero 16-digit hex ID distinct from spanId after normalization. |
| startTimeUnixNano, endTimeUnixNano | Required decimal integers in 1..9223372036854775807, end >= start. Accept digit strings or JSON unsigned integer tokens without fraction or exponent. Compare exactly, emit canonical quoted decimal. |
| kind, status.code, flags | Unsigned JSON integer tokens in 0..5, 0..2 and 0..4294967295 respectively. Omitted fields default to zero. Emit numeric values. |

Labels use separate `service`, `scope`, `version`, `span` namespaces. Each policy file contains at most 1024 distinct LF-terminated ASCII lines, one `field=value` per line. Match the entire decoded value, case-sensitive, with no padding or normalization. Policy values match `[A-Za-z0-9_.:/-]{1,128}`. Deny overrides allow. Replace every nonempty unlisted or denied label with the reserved literal `redacted`. Never infer names from payloads. Restrict policy entries to reviewed static identifiers, never customer data. IDs and timing still require private storage.

## Acknowledgements

All application responses to JSON exports are application/json. Fixed diagnostic messages contain no reflected values.

| Condition | Response |
|---|---|
| All valid, including empty | 200 `{}` |
| Some valid, others rejected | 200 after committing valid spans only, e.g. `{"partialSuccess":{"rejectedSpans":"2","errorMessage":"Check service, span identifiers and values"}}` |
| Nonempty, none valid | 400, no write |
| Queue full, decode busy or rate exceeded | 429 with Retry-After of 1 second |
| Storage unavailable or shutting down | 503 with Retry-After of 1 second |
| Other request errors above | Specified 4xx status |

Use JSON google.rpc.Status on each 4xx/5xx export failure, for example `{"message":"Bad trace request"}`. Fail the entire admissible subset when storage fails. A lost acknowledgement or uncertain sync can cause duplicates. No exactly-once guarantee.

## Commit, recover and export

Reserve a slot before writing a nonempty filtered batch. Never overwrite or evict a committed record. Each slot holds one compact request up to 1 MiB plus bounded metadata. Write a private 0600 temporary file, sync it, atomically rename on the same filesystem without replacement and sync the parent directory before replying. Use a persisted increasing sequence independent of request fields. Validate the manifest and records on startup before serving. Remove only verified uncommitted temporary files. Fail closed on corruption or ownership mismatches, preserving evidence for the operator.

In file mode the final artifact is one `<20-digit-sequence>.json` per batch in DIRECTORY. Its consumer archives it securely and removes it to free capacity. Recheck before each admission. No backend or network export is required.

In forward mode one worker selects the oldest eligible record, sends identical JSON bytes on every attempt and limits the whole transfer to 5 s. Persist attempt count and next eligible time across restarts. Maintain one exclusive writer per batch. Never follow redirects or log response content. For 200 require uncompressed JSON up to 64 KiB. For all other statuses classify by code first and close without retaining the body, even for HTML proxy errors.

* On valid 200 full or partial success, persist completion and reclaim space. Count rejected spans on partial success. Never schedule a retry for a recorded partial success. An unrecorded outcome can be replayed after a crash.
* Retry connection failures, disconnects, timeouts and HTTP 408, 429, 502, 503, 504 only. For retry number n starting at 1 use a random delay in [0.5, 1] times min(60, 2^(n-1)) seconds. Honor longer valid Retry-After values in seconds or HTTP-date. Persist the deadline in UTC and use monotonic scheduling within a run.
* After eight attempts, or on any other failure including wrong media, malformed 200, rejected count outside the batch, oversize response or invalid certificate, quarantine the batch durably. No automatic resend. Count it against capacity until manually reviewed and removed offline. Preserve later batches' progress. Reconcile uncertain outcomes using traceId and spanId at the sink.

GET /healthz returns 200 while the loop runs. GET /readyz returns 200 only when accepting and storage is writable with a free slot, otherwise 503. Both return fixed JSON status only. Authenticated GET /metrics returns a JSON snapshot of process totals for accepted, rejected and redacted spans, retries, downstream rejections, quarantined batches and refusals, plus occupied and maximum slots. Count redaction once per affected admitted span, including inherited labels. Keep metrics local. Give each replica a separate queue, with a common sink responsible for duplicate handling.

## Compatibility and non-goals

The template's stable CARDCHK and LUHNCHK examples must be retired only with explicit owner consent in the later implementation change. No published collector interface changes here. Protobuf, compression, metrics and logs ingestion, local spool import, probabilistic and tail sampling, enriched attributes, direct PostgreSQL export, self-tracing and the public factory visualization need follow-up proposals.
