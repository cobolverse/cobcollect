# cobcollect

A local, experimental OTLP/HTTP JSON trace collector in GnuCOBOL. It accepts authenticated trace batches, keeps a small projection, writes them to a private disk queue and optionally forwards them to one endpoint. The caller can finish while the sink is offline.

[Telemetry Factory](https://cobolverse.github.io/cobcollect/) · [HTTP and file contracts](specs/implemented/trace-receiver/SPEC.md) · [Architecture](docs/ARCHITECTURE.md) · [Tests and limitations](docs/TESTING.md)

## Try it on Linux

Use GnuCOBOL 3.2, gcc, make and the development packages for libcurl, libmicrohttpd and OpenSSL. Ubuntu 26.04 is the reference environment. Run from a fresh checkout.

~~~sh
make setup
make build
umask 077
d=$(mktemp -d)
mkdir "$d/queue"
openssl rand -hex 32 > "$d/token"
printf 'service=bench\nspan=ARITH\n' > "$d/allow"
export COBCOLLECT_MODE=file COBCOLLECT_DIRECTORY="$d/queue"
export COBCOLLECT_TOKEN_FILE="$d/token" COBCOLLECT_ALLOW_FILE="$d/allow"
build/cobcollect &
worker=$!
~~~

Use only the private loopback listener. Wait until readiness succeeds. Send a synthetic span and inspect the resulting file.

~~~sh
curl -fsS --retry 4 --retry-connrefused http://127.0.0.1:4318/readyz
printf 'Authorization: Bearer %s\n' "$(cat "$d/token")" > "$d/headers"
curl -fsS -H @"$d/headers" -H 'Content-Type: application/json' \
  --data-binary @examples/root.json http://127.0.0.1:4318/v1/traces
curl -fsS -H @"$d/headers" http://127.0.0.1:4318/metrics
cat "$d"/queue/*.json
~~~

Send SIGTERM to the worker when finished. An empty JSON reply means all spans were admitted. Check partialSuccess for mixed batches. Keep the credentials and output private. Archive each file before removing it to free capacity. Never edit the hidden journal.

## Forward to Cobserve

Use a separate, empty 0700 queue owned by the worker. Provision a second 64-character lowercase hex token file, readable only by its owner, matching the sink credential. Configure the receiver in the same isolated network namespace as the ingestion service.

~~~sh
mkdir "$d/forward"
export COBCOLLECT_MODE=forward COBCOLLECT_DIRECTORY="$d/forward"
export COBCOLLECT_ENDPOINT=http://127.0.0.1:4320/v1/traces
export COBCOLLECT_EXPORT_TOKEN_FILE="$d/store-token"
build/cobcollect
~~~

HTTPS export verifies the peer and hostname. HTTP export is limited to literal loopback. Use TLS termination for remote clients. The container starts as UID 10001. Mount queue and inputs with matching ownership or override the runtime user to match the host. Publishing a container port alone cannot reach a loopback-only listener.

## Recover a stopped queue

Restart with the original mode, destination, and policy files. The worker verifies both the queue and its private metadata before cleaning up a confirmed uncommitted write or a completed delivery. A partial temporary file, an unlisted entry or a digest mismatch stops startup with exit 1. Preserve the whole directory, including the hidden .cc subdirectory, for offline reconciliation. Do not erase a temporary file to force startup.

Readiness and new nonempty admissions return 503 if either directory loses its private 0700 mode. Restore ownership and permissions before resuming traffic. A failed sync can leave a batch on disk even when its caller saw a failure. Deduplicate at the sink.

## Operating limits

- The receiver allows 128 spans and 1 MiB per request, 100 authenticated trace requests per second and eight open connections. Readiness fails when storage has no free slot. The default is 256 slots, configurable up to 4096.
- The policy keeps reviewed label values only, redacts other names and drops unrelated fields. IDs and exact timestamps are still sensitive. Encrypt and quota storage separately.
- A durable commit precedes success for nonempty exports. Crash recovery permits duplicates. Use sink-side trace and span identity for reconciliation. Retryable failures back off with jitter. Permanent failures and exhausted retries retain a slot for offline review.
- This candidate handles traces only. Protobuf, gzip, metrics ingestion, logs ingestion and production sampling remain outside the supported subset.

## Verify

~~~sh
make test
make site-check
FULL=1 make validate
make coverage
~~~

The test suite needs port 4318 free. The coverage target uses adjacent [cobcov](https://github.com/cobolverse/cobcov) and [cobol2rust](https://github.com/cobolverse/cobol2rust) checkouts. Run the static site locally with make site followed by python3 -m http.server 8080 --directory build/pages. See [developer setup](docs/DEVELOPMENT.md) and the [static site contract](specs/implemented/interactive-pages/SPEC.md).

The template example interfaces have been retired with owner approval. No production readiness or full OTLP conformance is claimed.
