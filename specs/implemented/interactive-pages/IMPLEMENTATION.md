# The Telemetry Factory implementation

The reviewed FACTORY program in site/model is shared by GnuCOBOL and the cobgl JS compiler. Its integer tick logic handles admission, backoff, quarantine and FIFO selection. The cob3d renderer uses a stretched cube mesh, instanced steelwork and machine, conveyor and pallet passes. DOM labels use the current camera projection. A text view preserves controls, selection and metrics when WebGL is unavailable. Only site/model participates in the application COBOL dependency graph. The vendored engine has generated copybooks of its own and is pinned separately by scripts/engine.sha256 and its MIT notice.

- TC-PAGE-001 through 003 use tests/browser/model.mjs. The two runtimes agreed over 5,000 seeded settings and sequences, including slot IDs, deadlines and counters.
- TC-PAGE-004 uses the synthetic loopback harness in tests/integration/outage.py. The release manifest identifies the producing revision and fixture SHA-256. Run on Linux x86-64 under WSL with GnuCOBOL 3.2. The recording preserves measured times and aggregate counts. Positions in replay represent occupied slots, without inferring unobserved pallet IDs.
- TC-PAGE-005 through 009 use tests/browser/site.cjs and scenario.cjs. Chrome with SwiftShader rendered desktop and mobile emulation at 1440 and 390 CSS pixels. Selection persisted after an injected context loss. A malformed manifest cleared the display and Retry restored it. Hardware, assistive technology and zoom coverage require separate review.
- TC-PAGE-010 uses fixed ticks and selection checks. Reviewed reference swatches, simultaneous projection and pixel tolerance baselines remain pending.
- TC-PAGE-011 packages the checked allowlist with make site. The Pages workflow publishes only the generated release tree from main. A local build does not demonstrate deployment.

The collector's portable mutation target is independent of the browser model. See the trace receiver implementation ledger for the measured score.
