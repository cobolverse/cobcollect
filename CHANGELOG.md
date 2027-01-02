# Changelog

All notable changes to this project are documented here. The format is
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Preserve unrecognized temporary files and completed batches when startup detects an ambiguous queue. Validate the complete spool before reclaiming verified files.
- Return 503 on readiness and nonempty admissions if a queue directory loses its private permissions.

- Keep full validation from recursively invoking evaluations inside the isolated grading checkout.

### Added

- Created from cobolverse/cob_template.
- Implemented an experimental [trace receiver](specs/implemented/trace-receiver/SPEC.md) with label policies, exact timestamps, private files, durable forwarding, retry and quarantine.
- Added [The Telemetry Factory](specs/implemented/interactive-pages/SPEC.md), a cob3d simulation and synthetic outage replay.

### Removed

- Retired the template CARDCHK and LUHNCHK examples with owner approval.
