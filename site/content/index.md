+++
title = "quartz"
description = "Crystal-native dev framework for Flipper Zero"
weight = 1
+++

# quartz

**Crystal-native dev framework for Flipper Zero.** Offline-first, single-binary, no Python runtime, no cloud account. Your device, your laptop, a serial cable.

quartz exists because the Flipper Zero toolchain has accreted into browser apps, Python wrappers, and vendor-locked mobile clients. Bug bounty hunters, red-teamers, and Crystal developers deserve a local-first alternative: a static binary that talks protobuf over serial, parses `.sub`/`.nfc`/`.ir`/`.ibtn`/`.rfid` without shipping the bytes anywhere, and compiles FAPs by wrapping `ufbt`. Federated `.sig` taps are designed to be shared between trusted peers, not uploaded to someone else's lab.

This is engineering-honest software. Phase 0 was scaffolding. Phases 1–4 cover serial RPC, FAP builds, a host-side furi-HAL simulator, and signal parsers. Phase 5 ships the TUI and this docs site. Every subcommand on this page states exactly what works today and what still prints `todo`. Read [Compatibility](/compatibility/) before you wire it into a workflow.

## Install

```sh
git clone https://github.com/kdairatchi/quartz && cd quartz
shards install
shards build quartz --release
```

Requires Crystal `>= 1.19.1`.

## Quickstart

```sh
quartz devices                             # list attached Flipper devices
quartz rpc ping /dev/ttyACM0               # protobuf ping round-trip
quartz build ./my-app --variant momentum   # compile a FAP via ufbt wrap
quartz signal info ./foo.sub               # parse a signal file (data only)
quartz signal id   ./foo.sub               # canonical content id (q1:sha256...)
```

Next: [Getting Started](/getting-started/) · [CLI reference](/cli/) · [Architecture](/architecture/).

## Audience

- **Bug bounty hunters** who need repeatable RF / NFC / IR capture without SaaS telemetry.
- **Flipper owners** who want a tool that respects their file layout and firmware variant.
- **Crystal developers** looking for a non-trivial systems project with protobuf, termios, and a HAL shim.

## License

MIT. Signal parsers are data-only. Transmit gates are enforced at parse time — see [Legal](/legal/).
