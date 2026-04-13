# quartz

Crystal-native dev framework for Flipper Zero.

## Why quartz?

- **Offline-first.** No browser, no cloud, no account. Your device, your laptop, a serial cable.
- **Crystal-native.** Single static binary, no Python runtime, no node_modules.
- **Federated signal taps.** `.sig` bundles are designed to be shared between trusted peers, not uploaded to someone else's lab.
- **Honest scope.** Phase 0 is scaffolding. Most subcommands print `todo` today. See ROADMAP.md.

## Install

```sh
git clone https://github.com/ProwlrBot/quartz && cd quartz
shards install
shards build quartz --release
```

Requires Crystal `>= 1.19.1`.

## Quick start

```sh
quartz connect /dev/ttyACM0        # attach to a device over serial
quartz rpc ping                    # protobuf ping (Phase 1, in progress)
quartz repl                        # interactive session
quartz sim ./my-app                # run under a furi-HAL shim (Phase 3)
```

## Status

What works today:

- Serial transport (raw I/O, unpolished)
- Sim transport (in-memory, for tests)
- AI router with Ollama backend live, Claude stub
- CLI subcommand table, specs, ameba lint

What's coming (see [ROADMAP.md](ROADMAP.md)):

- **Phase 1** — termios-correct serial + Flipper RPC protobuf (`quartz rpc ping` ~9h per docs/PROTOBUF_PLAN.md)
- **Phase 2** — `quartz build` replaces `ufbt`
- **Phase 3** — `quartz sim` against furi-HAL shim
- **Phase 4** — signal capture/replay + federated `.sig` taps
- **Phase 5** — TUI + editor extensions

## License

MIT. See [LICENSE](LICENSE).
