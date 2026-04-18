+++
title = "Getting Started"
description = "Install quartz and run your first commands"
weight = 10
+++

## Prerequisites

- Crystal `>= 1.19.1`
- A Flipper Zero (optional for parser-only work)
- `ufbt` on PATH if you want `quartz build` to compile FAPs

## Build from source

```sh
git clone https://github.com/kdairatchi/quartz
cd quartz
shards install
shards build quartz --release
```

The binary lands at `./bin/quartz`.

## First commands

```sh
./bin/quartz --version
./bin/quartz devices
./bin/quartz rpc ping /dev/ttyACM0
```

## Parse a signal file

Signal parsers are data-only. They never transmit.

```sh
./bin/quartz signal info ./examples/signals/foo.sub
./bin/quartz signal id   ./examples/signals/foo.sub
```

## Build a FAP

```sh
./bin/quartz build ./my-app --variant momentum --channel release
```

Variants: `stock`, `unleashed`, `momentum`, `roguemaster`. Channels: `release`, `rc`, `dev`.

## Host-side simulator

See [Architecture](/architecture/) and `examples/sim-counter` in the repo for a working Crystal-DSL app.

## Config file

quartz reads `~/.config/quartz/config.yml` (respects `$XDG_CONFIG_HOME`). See [Configuration](/configuration/).
