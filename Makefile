.PHONY: spec lint flaw check build release

spec:
	crystal spec

lint:
	./lib/ameba/bin/ameba src/ spec/

flaw:
	flaw scan . --baseline .flaw-baseline.json --fail-on high

check: spec lint flaw

build:
	shards build --release

release:
	@echo "release: not wired up yet (would tag, build, upload)"
