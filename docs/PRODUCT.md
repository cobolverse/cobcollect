# Product

A batch job sends a bounded subset of JSON traces to an authenticated listener over loopback. A successful durable write separates that job's availability from the backend. The operator chooses between collecting files and forwarding them to one destination.

[The receiver specification](../specs/implemented/trace-receiver/SPEC.md) defines every configuration field and response. Each replica owns one private queue. Quarantine is deliberately visible in capacity and readiness. The operator must preserve and reconcile failed batches offline before freeing slots. The [factory](../specs/implemented/interactive-pages/SPEC.md) shows how outages propagate under a deterministic load and can replay a real synthetic run.

The current implementation is a first integration candidate. Operators should complete failure injection and independent interoperability checks before relying on it for production workloads.
