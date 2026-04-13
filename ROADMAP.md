# roadmap

Phases are sequential. Each one ships when its acceptance criteria are green.

## Phase 0 — scaffold (done)

- Shard layout, `Quartz::VERSION`, MIT license.
- `Quartz::Transport` abstract base with `Serial`, `BLE` (stub), `Sim`.
- `Quartz::AI::Router` dispatching to Ollama (live) / Claude (stub).
- `quartz` CLI with subcommand table: `init connect repl build rpc sim signal tap`.
- Specs for sim transport, CLI entrypoint, AI router.
- Ameba + editorconfig + CI.

**Acceptance:** `shards build quartz && crystal spec` both green on Linux.

## Phase 1 — transport + RPC

- Real serial line discipline: raw mode, VMIN/VTIME via termios ioctl.
- Flipper RPC protobuf decoding (hybrid codec per `docs/PROTOBUF_PLAN.md`).
- `quartz rpc ping` against a real device over `/dev/ttyACM0`.
- `quartz rpc` surface for `ping info ls cat put app-start`.
- Integration test: ping round-trip against `Sim` populated with canned frames.

**Estimate:** ~9 hours for `quartz rpc ping` end-to-end (see `docs/PROTOBUF_PLAN.md`
section "Effort estimate"). Remaining verbs add ~8 hours once the envelope is solid.

**Acceptance:** `quartz rpc ping` returns a non-zero round-trip time against a
physical Flipper Zero; `crystal spec` green on a host without a device.

## Phase 2 — build

- `quartz build <app-dir>` replaces `ufbt` end-to-end.
- Toolchain bootstrap: fetch firmware SDK, cache in `~/.cache/quartz/sdk/<hash>`.
- Parse `application.fam` → compile → emit `.fap`.
- `quartz build --watch` rebuilds on file change.

**Acceptance:** A sample app builds to a `.fap` that loads on device without `ufbt`.

## Phase 3 — sim

- `quartz sim <app>` runs a `.fap` against a furi-HAL shim.
- GUI canvas rendered to terminal (ANSI; optional `sixel`).
- Input injection: keybinds → Flipper D-pad + OK/back.
- Deterministic replay for regression tests.

**Acceptance:** A Phase-2 `.fap` runs for N frames under `quartz sim` and its
frame hash is reproducible across runs.

## Phase 4 — signal + federated taps

- `quartz signal` capture/replay over sub-GHz / IR / NFC (requires Phase 1 RPC).
- `.sig` bundle format: metadata + IQ samples + provenance.
- Federated tap protocol: signed publish of captures to a mesh of trusted peers.
- Local index + search.

**Acceptance:** Capture → bundle → verify signature → replay on a second device.

## Phase 5 — TUI + editor extension

- Full-screen TUI covering Phase 1–4 workflows.
- VS Code + Zed extensions: build/flash/sim commands, inline `.fap` diagnostics.

**Acceptance:** TUI ships as a subcommand; editor extensions land in their
respective marketplaces.
