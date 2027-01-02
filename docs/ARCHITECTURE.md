# Architecture

[Declared dependencies](../project.yaml) · [Generated graph](architecture.mmd)

1. COBCOLLECT runs a serialized event loop. The Linux adapter CCIO drives libmicrohttpd in external polling mode and one libcurl multi transfer. It suspends an admitted request while the COBOL decoder runs. The outbound buffer has independent storage.
2. CCFILTER uses a depth-bounded cursor, an iterative pre-order index and explicit UTF-8 lengths. It validates skipped subtrees and reconstructs messages from allowed fields. CCTS normalizes exact positive signed 64-bit timestamps in decimal text. The public call record is [CCREC](../src/copy/CCREC.cpy). CCACK shares the parser for export results.
3. The native queue holds a directory lock. One private journal records mode and destination binding, policy hashes, sequence, per-file integrity, deadlines and completion. The implementation persists whole snapshots. Recovery first verifies all referenced files, temporary bytes and both directory inventories without removing anything. Only after that pass can it retire completed exports or discard a verified uncommitted snapshot or unpublished payload. It requires Linux renameat2, advisory locks and directory fsync on a single filesystem. Snapshot layout is private and architecture dependent. Do not migrate live queues across builds.
4. An attempt is persisted before sending. COBCOLLECT classifies transfer results. The adapter persists retry or quarantine, or records completion before unlink. A crash after the sink accepts data and before the completion sync can replay that request.
5. The static site compiles FACTORY through cobgl and draws instanced geometry through cob3d. It also reads a pinned synthetic counter fixture. The service has no dependency on the site.

The native adapter currently owns configuration, durable metadata and counters. These responsibilities go beyond the initial binding design. The standalone codec uses bounded binary indexes outside the portable mutation target. See the [implementation notes](../specs/implemented/trace-receiver/IMPLEMENTATION.md) for verification scope.
