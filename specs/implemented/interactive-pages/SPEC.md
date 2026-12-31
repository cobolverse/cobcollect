---
id: interactive-pages
title: The Telemetry Factory
status: implemented
owner: "@iladin"
approved_by: "@iladin"
interfaces: [pages]
---

# The Telemetry Factory

## Purpose

An isometric steel mill with orange gantries and blue conveyor tracks makes admission, waiting, refusal and retry visible at separate stations. One pallet represents a batch. Print its exact span count.

## Behaviour

1. Set input 0–1000 spans/s, capacity 1–64 batches, batch size 1–128 spans, sampling 0–100%, export latency 1–20 ticks and outage on or off. Defaults are 100, 8, 10, 100%, 2 and off. Lock numeric inputs while running. Reset clears all counts. Toggle outage without clearing the queue.
2. Advance in 100 ms ticks. Accumulate offered spans using integer tenths. For each offer add the percentage to a remainder, retain on reaching 100 and subtract 100 then. Use a partial loading pallet until batch size is met. A completed pallet needs a free slot or is refused at the gate. The capacity includes the active shipment. Show refused spans as backpressure, never successful delivery.
3. At each tick finish due exports first, then admit offers and dispatch the oldest eligible waiting batch if the single exporter is idle. Completion during outage schedules another attempt after 10, 20, 40, 80, 160, 320 or 600 ticks. Quarantine at the eighth failure, retaining the slot. A successful departure frees the slot. Inspect each pallet's wait, attempts and next deadline. Show queue occupancy, exporter status, refusals, retries and quarantine in text.
4. Label this deterministic simulation. Sampling, batch formation and fixed retry delays are educational controls. A separate recorded mode replays actual collector observations without adjustable parameters.

Support Pause, Step and Reset without requiring a pointing device. Start paused on reduced-motion preference, disable drift, camera easing, pulses and continuous playback there, and update each step instantly. Keep the same data and controls on loss of WebGL 2. Missing or invalid fixture data clears the scene and offers a specific error, Retry and the documentation. Keep all fixture text inert.

## Public site contract

Serve relative static assets under `/cobcollect/`. Provide linkable #demo, #install, #api, #architecture, #examples and #benchmarks sections. Include actual tested commands from the matching release, documented limits, a reproducible example, the repository and sibling project links. For every measured result show environment, revision, workload and method. Otherwise state that no result exists. Show synthetic data provenance adjacent to the demo.

## Compatibility and scope

This adds an experimental static interface after trace-receiver. No stable product API changes. No live backend, credentials, production telemetry, user uploads, third-party analytics or external runtime dependencies.
