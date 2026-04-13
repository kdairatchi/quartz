# Contributing

Thanks for looking. Keep it simple.

## Requirements

- Crystal `>= 1.19`
- A Flipper Zero (optional — `Sim` transport covers most specs)

## Setup

```sh
shards install
crystal spec
bin/ameba
```

## Workflow

1. Fork, branch from `main`.
2. Write the test first where it's practical.
3. Run `crystal spec` and `bin/ameba` before pushing.
4. Use Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`).
5. Open a PR against `main`. Keep PRs small and reviewable.

## Scope

- Security-sensitive changes (transport, RPC framing, signal bundles) get extra review.
- No generated code in commits without the generator and a `make` target.

No CLA. By submitting a PR you agree the contribution is MIT-licensed.
