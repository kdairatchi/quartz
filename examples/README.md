# quartz examples

Small, runnable examples. Each demonstrates exactly one thing.

| directory      | what it demonstrates                                                  |
|----------------|-----------------------------------------------------------------------|
| `hello-fap/`   | Minimal Flipper Zero external app (FAP): `application.fam` + `hello.c` printing "Hello from quartz" to the canvas. Build with `ufbt` (or `quartz build` once Phase 2 lands). |
| `signal-dump/` | Crystal script that parses a `.sub` / `.nfc` / `.ir` / `.ibtn` / `.rfid` file, prints the fields, runs a parse→dump→reparse round-trip, and prints the content id. |
| `sim-counter/` | Counter app written against the Crystal-DSL host simulator (`Quartz::Simulator::App`): OK increments and pulses the LED, Back exits. Sketches FAP shape before C port. |

## signal parsers: data only

All signal code under `src/quartz/signal/` is **data only**. It reads Flipper
File Format captures into structs and writes them back. It does NOT decode
rolling codes, derive keys, emit RF, or replay captures.

RF transmission is regulated (FCC Part 15, ETSI EN 300 220, local equivalents)
and unauthorized replay of third-party captures may be illegal in your
jurisdiction. Replay / emit features will land in Phase 4 behind an explicit
legal-acknowledgement gate.

## fixtures

Spec fixtures in `spec/fixtures/**` are hand-synthesized from the Flipper File
Format docs. They contain no third-party GPL content; quartz is MIT.
