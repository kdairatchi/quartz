# roadmap

## Phase 0 — scaffold (done)

- shard layout, `Quartz::VERSION`, MIT license
- `Quartz::Transport` abstract base with `Serial`, `BLE` (stub), `Sim`
- `Quartz::AI::Router` dispatching to Ollama (live) / Claude (stub)
- `quartz` CLI with subcommand table: `init connect repl build rpc sim signal tap`
- specs for sim transport, CLI entrypoint, AI router
- ameba + editorconfig + CI matrix (latest + nightly)

## Phase 1 — transport + RPC

- real serial line discipline (raw mode, VMIN/VTIME via termios ioctl)
- Flipper Zero RPC protobuf decoding (generated bindings in `src/quartz/rpc/pb/`)
- `quartz rpc <verb>` surfacing storage / system / gui / gpio endpoints
- `quartz connect` promoted to real REPL-over-RPC with colored frame dump
- integration test: ping round-trip against `Sim` populated with canned frames

## Phase 2 — build

- `quartz build <app-dir>` replaces `ufbt` end-to-end
- toolchain bootstrap: fetch firmware SDK, cache in `~/.cache/quartz/sdk/<hash>`
- manifest (`application.fam`) parser → compile → `.fap` artifact
- `quartz build --watch` rebuild on file change

## Phase 3 — sim

- `quartz sim <app>` runs a `.fap` against a furi-HAL shim
- GUI canvas rendered to terminal (ANSI + optional `sixel`)
- input injection: keybinds mapped to Flipper directional pad + OK/back
- deterministic replay for regression tests

## Phase 4 — signal + federated taps

- `quartz signal` capture/replay over sub-GHz / IR / NFC (requires Phase 1 RPC)
- `.sig` bundle format: metadata + iq samples + provenance
- federated tap protocol: signed publish of captures to a mesh of trusted peers
- local index + search

## Phase 5 — TUI + editor extension

- full-screen TUI (ncurses via `crysterm` or equivalent) covering Phase 1–4
- VS Code + Zed extensions: build/flash/sim commands, inline fap diagnostics
