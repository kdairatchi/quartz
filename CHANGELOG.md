# Changelog

All notable changes to quartz are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versioning: [SemVer](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-04-18

### Added
- RPC: system surface — `info`, `ls`, `df`, `stat`, `md5`, `reboot`, real connect (`b9c9a28`).
- RPC: storage — `read`, `rm`, `mkdir`, `mv`, chunked `write` (`364e005`, `e8f34ac`).
- RPC: GUI input injection with session-aware PRESS+SHORT+RELEASE burst (`419bd4d`).
- RPC: screen streaming with braille/pixel render + styles (`49d6d47`).
- RPC: screenshot — save one frame as PBM / XBM / raw (`e56ec5c`).
- RPC: app control — `start`, `exit`, `load`, `lock`, `button` (`033d6f6`).
- RPC: system extras — time, alert, power (`0947f2b`).
- Build: native `arm-none-eabi-gcc` path replaces ufbt for `--native` (`b778f55`).
- Build: m4 symbol resolution via weak-stub library from `api_symbols.csv` (`8cf56b7`).
- Build: golden-byte diff end-to-end native compile integration test (`765824e`).
- Build: heatshrink2 icon encoding via shell-out to heatshrink CLI (`c92cd9b`).
- Build: native 1-bit PNG output for screenshots (no ImageMagick needed) (`91ae268`).
- Agent: LLM-driven agent loop that drives the Flipper via RPC (`24a88ea`).
- Agent: plan mode — model writes a reviewable macro, no live device (`a4fc0e6`).
- Plugin: YAML plugin framework — declarative addons, no recompile (`1fe41bd`).
- Macro: record/replay RPC action sequences as YAML addons (`c7eb893`).

### Changed
- AI: surface real ollama error body + model-not-found hint (`400178a`).
- Docs: repo rehomed from `ProwlrBot/quartz` to `kdairatchi/quartz`.
- Docs: README banner added.
- Docs: `SECURITY.md` linked from README.

### Removed
- Docs site: ripped abandoned hwaro scaffold. README + ROADMAP + docs/ are the source. A proper docs site will land via shipr in a later phase.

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

[Unreleased]: https://github.com/kdairatchi/quartz/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/kdairatchi/quartz/releases/tag/v0.2.0
[0.1.0]: https://github.com/kdairatchi/quartz/releases/tag/v0.1.0
