+++
title = "CLI Reference"
description = "Every quartz subcommand, flag, and exit code"
weight = 20
+++

Generated from `src/quartz/cli.cr`. All subcommands: `init connect repl devices build rpc sim signal tap`.

## Global flags

| Flag | Description |
|------|-------------|
| `-h`, `--help`    | Print help and exit |
| `--version`       | Print version and exit |
| `-v` alone        | Print version (legacy) |
| `-v` / `-vv` / `-vvv` | Increase log verbosity (overrides `QUARTZ_LOG`) |

## Status legend

- **works** — usable today
- **stub**  — prints `todo` / `not yet implemented`
- **partial** — some actions work, others stub

## Subcommands

### `quartz devices` — works

List attached Flipper devices. Enumerates `/dev/ttyACM*` on Linux/macOS.

```
PORT          NAME        SERIAL      VARIANT
/dev/ttyACM0  flipper     flip_xxxx   momentum
```

Exit codes: `0` success, `2` platform not implemented.

### `quartz rpc ping [port]` — works

Round-trips a protobuf `Main` ping over serial framing. Default port is `Quartz::Serial::DEFAULT_PATH`. Prints the echoed payload as hex.

```sh
quartz rpc ping /dev/ttyACM0
```

### `quartz build [dir] [--variant] [--channel]` — works

Wraps `ufbt`. Resolves the SDK via `Quartz::SDK::Cache`, then invokes `Quartz::Build::Driver#compile`. Prints `built: <fap_path>`.

Flags:
- `--variant stock|unleashed|momentum|roguemaster` (default `stock`)
- `--channel release|rc|dev` (default `release`)

Requires `ufbt` on PATH.

### `quartz signal <info|id> <path>` — works (data-only)

Parses `.sub`, `.nfc`, `.ir`, `.ibtn`, `.rfid`. Prints fields or the canonical content id `q1:sha256:...`. Replay / emit is gated — see [Legal](/legal/).

### `quartz sim [run <path>]` — partial

`quartz sim` (no args) prints help. `quartz sim run` is a stub for phase 3.1 — today the simulator is Crystal-DSL only (see `examples/sim-counter`).

### `quartz init [dir]` — stub

Will scaffold a FAP at `dir`. Currently prints a placeholder.

### `quartz connect <port>` — stub

Will attach to a device over serial for an interactive session. Currently prints a placeholder.

### `quartz repl` — stub

Interactive Crystal REPL against the connected device. Planned.

### `quartz tap` — stub

Federated signal tap — planned for Phase 4.

## Environment

- `QUARTZ_LOG` — `error|warn|info|debug|trace` (overridden by `-v` flags)
- `XDG_CONFIG_HOME` — location of `quartz/config.yml`
