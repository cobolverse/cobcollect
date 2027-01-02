# Testing

Run make validate with 127.0.0.1 port 4318 free. FULL=1 adds mutation and the five agent evaluation self-checks. No external network is needed for the standard test inputs.

| Command | Evidence |
|---|---|
| make unit | Cutlass examples at exact time boundaries |
| make property | 5,000 deterministic compact JSON cases, exact Python integer oracle, idempotence, malformed subtrees and count resets |
| make golden | Repeated filter calls in a debug build compared against byte-level expected output |
| make integration | Authenticated loopback requests, grouped spans, limit handling, restart, corrupted records, refusals and downstream responses |
| make coverage | cobcov via cobol2rust on CCTS |
| make mutation | src/lib only, minimum 95 percent |
| make site-check | Checked static inventory and 5,000 generated FACTORY sequences compared across native and JS targets |

Replay with PROP_SEED=19121 PROP_CASES=5000 make property. The integration runner creates fresh private secrets and directories. The outage harness writes build/outage.json without request content. Its small controlled workload measures recovery. No steady-state throughput estimate follows from this run.

For browser tests provide playwright-core via NODE_PATH and install Chrome. Run node tests/browser/site.cjs. The server hosts the real static assets under the project prefix. The test exercises desktop and narrow viewport emulation in software WebGL, fallback without WebGL, keyboard activation, selection, a simulated context loss and recovery from an invalid manifest. Separate manual review is still needed for assistive technologies, hardware and color baselines.

## Recovery fault tests

Run make build/queue-probe and then python3 tests/integration/crash.py. The Linux test linker wraps fsync in a dedicated executable linked to the production queue object. No fault hooks are installed in the service. Each of 14 sync calls in reservation, publication, attempt accounting, completion and reclamation is interrupted twice. One run exits immediately and the other simulates a full device. Each resulting spool is reopened twice to check idempotence. The test never contacts a backend.

These checks simulate a process exiting and a syscall failing. They do not simulate storage hardware, write-cache loss, short writes or a power cut during the rename itself.

## Interoperability

The opt-in tests/integration/interop.py accepts three external synthetic JSON exports and two local destinations. Check its --help output before running. Verify persistence independently at the store. See the [case ledger](../specs/implemented/trace-receiver/IMPLEMENTATION.md) for remaining release evidence.
