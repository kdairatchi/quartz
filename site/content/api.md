+++
title = "API & Module Map"
description = "High-level tour of the quartz Crystal modules"
weight = 30
+++

Everything lives under the top-level `Quartz` module.

## Transport — `Quartz::Serial`, `Quartz::Simulator::Transport`, `Quartz::Transport::BLE`

Thin byte channels used by RPC. `Serial` uses termios raw mode with VMIN/VTIME. `Sim` is in-memory for tests. `BLE` is an interface-only stub (raises `NotImplementedError`).

Source: `src/quartz/transport/`.

## RPC — `Quartz::RPC`

Varint framing + protobuf envelope for Flipper's Main protocol. Ships with a working `Client#ping`. Message types live in `src/quartz/rpc/messages.cr` and `pb.cr`.

Source: `src/quartz/rpc/` (`client.cr`, `frame.cr`, `messages.cr`, `pb.cr`, `varint.cr`).

## SDK — `Quartz::SDK`

Firmware SDK cache and variant registry. Supports `stock | unleashed | momentum | roguemaster` across `release | rc | dev` channels. Downloads are deferred to `ufbt`'s own cache when direct fetch fails.

Source: `src/quartz/sdk/` (`cache.cr`, `downloader.cr`, `manifest.cr`, `variant.cr`).

## Build — `Quartz::Build::Driver`

`Driver#compile` invokes `ufbt` against a resolved SDK path and returns the emitted `.fap` path. Errors raise `Quartz::Build::UfbtMissing` or `Quartz::Build::Error`.

Source: `src/quartz/build/driver.cr`.

## FAM — `Quartz::FAM::Parser`

`application.fam` tokenizer. Parse-only — never executes Python.

Source: `src/quartz/fam/parser.cr`.

## Signal — `Quartz::Signal`

Data-only parsers for `.sub`, `.nfc`, `.ir`, `.ibtn`, `.rfid` plus the canonical `ContentId` (q1:sha256 of the normalized form). `Signal::Trust` and `Signal::Legal` enforce the transmit gate.

Source: `src/quartz/signal/` (`sub_ghz.cr`, `nfc.cr`, `infrared.cr`, `ibutton.cr`, `rfid.cr`, `fff.cr`, `content_id.cr`, `trust.cr`, `legal.cr`, `tap.cr`).

## Simulator — `Quartz::Simulator`

Host-side furi-HAL shim: GUI buffer, input events, storage, notification, radio stubs. Radio stubs record calls but never transmit.

Source: `src/quartz/simulator/` (`app.cr`, `context.cr`, `hal.cr`).

## AI — `Quartz::AI`

Router with Ollama backend live, Claude backend stubbed. Used by the planned REPL for signal summarization.

Source: `src/quartz/ai/` (`router.cr`, `ollama.cr`, `claude.cr`).

## Ext — `Quartz::Ext`

Extension surface for third-party plugins (editor integration, custom parsers). See [Extending](/extending/).

Source: `src/quartz/ext/`.

## CLI — `Quartz::CLI`

Argument dispatch. See [CLI Reference](/cli/).

Source: `src/quartz/cli.cr`, `src/quartz/cli/verbose.cr`.

## Cross-cutting

- `Quartz::Config` — YAML config loader (`~/.config/quartz/config.yml`)
- `Quartz::QLog` — structured logging with verbosity levels
- `Quartz::Error` — base exception hierarchy
