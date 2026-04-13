# Changelog

All notable changes to quartz are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versioning: [SemVer](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-04-13

### Added
- Initial scaffold: Crystal-native dev framework for Flipper Zero (offline, scriptable, federated).
- RPC transport: varint framing + termios serial (`23b22d5`).
- RPC envelope: protobuf envelope with ping round-trip (`15b6db1`).
- Phase 2 foundation: SDK cache, build driver, fam, signal, log, config, devices (`9fe3dd7`).
- SDK: real downloader, build driver hardening, fam diagnostics (`ced85fc`).
- Simulator: host-side furi-HAL shim and event-driven App DSL (`560b176`).
- Signal: legal replay gate and TOFU tap trust via HMAC-SHA256 (`6b222eb`).
- Ext: plugin registry, integration suite, Makefile (`901886f`).

### Security
- CI security workflow: gitleaks + trivy (`757b4a0`).
- SSRF allowlist, ameba lint integration, flaw baseline (`3ecbbeb`).

[Unreleased]: https://github.com/kdairatchi/quartz/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/kdairatchi/quartz/releases/tag/v0.1.0
