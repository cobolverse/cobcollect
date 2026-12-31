# Trace receiver design

## Ownership and proposed manifest changes

Only change the manifest after approval, on an implementation branch with the maintainer's protected-path label. Retain all quality thresholds and constraints. Replace the sample entry point with `{program: COBCOLLECT, component: app, binary: build/cobcollect}`. Register four experimental interfaces with spec `specs/implemented/trace-receiver/SPEC.md`. These are `cobcollect` (cli), `traces-http` (api), `trace-files` (file) and `CCFILTER` (call, record `src/copy/CCREC.cpy`).

| Component | Path and dependencies | Responsibility |
|---|---|---|
| copybooks | src/copy, none | Fixed display layouts |
| lib | src/lib, copybooks | Decode, validate, filter, encode, select retry and admission actions in portable COBOL. No I/O. Keep this mutation target. |
| platform | Add src/platform, subprogram, [copybooks] | COBOL adapter around native transport, clock, random jitter, constant-time comparison and durable file primitives |
| app | src/app, [lib, copybooks, platform] | COBOL event loop, configuration, signal handling, metrics, scheduling and disk state |
| tests | tests, [lib, app, copybooks, platform] | Existing gates plus interoperability, recovery and load orchestration |

Extend no_go_to to platform and retain no_cycles. Request human dependency review for libmicrohttpd for HTTP framing, libcurl for asynchronous export, OpenSSL for token comparison, randomness and file integrity digests, and POSIX filesystem bindings. Record reviewed versions in toolchain and pin the build environment before adding dependencies. Keep native bindings free of signal semantics. Require [peer and hostname verification](https://curl.se/libcurl/c/CURLOPT_SSL_VERIFYHOST.html). Do not include secrets in manifests. Reserve a dedicated volume with a quota covering SLOTS plus journal and temporary space. Require filesystem support for directory sync, advisory locks and atomic rename.

## Filter contract

Use `CALL "CCFILTER" USING CC-REC`. All sizes count bytes. Policy rows consist of one namespace, equals sign and exact value, space padded. Only row prefixes up to each count are active. Validate lengths and counts before indexing. Reset every output on each call. Return blank output and length zero for empty success and failures. Reject invalid caller arguments as CC-BAD, and limit overflows as CC-LARGE. Return CC-BAD for all rejected and CC-SOME only for mixed input. CC-REDACTED counts admitted spans with one or more replacements, including inherited labels.

```cobol
       01 CC-REC.
          05 CC-INPUT-LENGTH PIC 9(7).
          05 CC-INPUT        PIC X(1048576).
          05 CC-ALLOW-COUNT  PIC 9(4).
          05 CC-ALLOW        PIC X(136) OCCURS 1024.
          05 CC-DENY-COUNT   PIC 9(4).
          05 CC-DENY         PIC X(136) OCCURS 1024.
          05 CC-STATUS       PIC X(2).
             88 CC-OK        VALUE "00".
             88 CC-SOME      VALUE "01".
             88 CC-BAD       VALUE "40".
             88 CC-LARGE     VALUE "41".
          05 CC-ACCEPTED     PIC 9(3).
          05 CC-REJECTED     PIC 9(3).
          05 CC-REDACTED     PIC 9(3).
          05 CC-OUTPUT-LENGTH PIC 9(7).
          05 CC-OUTPUT       PIC X(1048576).
```

Use a fixed-depth token stack and byte slices, indexing each retained field before projection so arbitrary member order works. Compare decoded strings with explicit lengths, avoiding COBOL trailing-space equality. Validate skipped subtrees structurally. Parse integer text directly. No floating-point timestamp conversion. One reusable filter record belongs to the event loop. An independent outbound buffer prevents a slow upstream from retaining inbound storage.

## Alternatives and risks

[cobstd JSON](https://github.com/cobolverse/cobstd/blob/0a5155faa77853ee8303c0078b6e23a7918b60dd/copy/JSON.cpy) has 32,000 input bytes, 1,024 value bytes and 64 key bytes. Scaling the entry count alone cannot cover 1 MiB. Its COMP-5 fields also conflict with the portable core. Propose a bounded streaming API upstream before taking on a general parser. Until available, limit the implementation to the projection and compare against a reference decoder. Do not fork cobstd. Synchronous forwarding makes the job depend on downstream availability. An in-memory-only queue loses acknowledged data on a crash.

The durable manifest must bind mode, endpoint and policy digests. Journal each sequence reservation, attempt, completion and quarantine under a private metadata subdirectory, replacing snapshots atomically with fsync. Include length and SHA-256 digest per payload. Never persist auth headers. After restart reconcile completed entries before retry selection, preserving uncertainty if a crash occurred between delivery and recording success. Stop on ambiguous local state. Before changing policy or destination, drain or archive the old directory under the original policy. The operator owns encrypted storage, access, retention and offline removal of quarantine.
