# quartz

Crystal-native dev framework for Flipper Zero. Offline, scriptable, federated.

![ci](https://img.shields.io/badge/ci-pending-lightgrey)
![crystal](https://img.shields.io/badge/crystal-%3E%3D1.19.1-black)
![license](https://img.shields.io/badge/license-MIT-blue)

## install

```sh
shards add quartz
```

or clone and build:

```sh
git clone https://github.com/ProwlrBot/quartz && cd quartz
shards install
shards build quartz
```

## usage

```sh
quartz init my-app                 # scaffold a Flipper app
quartz connect /dev/ttyACM0        # attach to a device over serial
quartz repl                        # interactive session against a connected Flipper
quartz build ./my-app              # compile a .fap (todo)
quartz sim ./my-app                # run under a furi-HAL shim (todo)
```

## status

| area          | state                  |
|---------------|------------------------|
| serial io     | real, unpolished       |
| BLE           | stub (raises)          |
| sim transport | real (in-memory)       |
| init/connect  | stubs, print status    |
| build/rpc/sim | not wired              |
| ai router     | ollama live, claude stub |

quartz is in Phase 0: the layout, transport abstraction, and AI router are in
place. Most subcommands print `todo`. See [ROADMAP.md](ROADMAP.md) for what
lands next.

## why

lab.flipper.net is browser-bound and proprietary. quartz aims to give you the
same iteration loop in a terminal, scriptable, with a transport layer that can
grow federated taps later.

## license

MIT. See [LICENSE](LICENSE).
