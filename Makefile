.PHONY: spec lint build release

spec:
	crystal spec

lint:
	./bin/ameba || crystal run lib/ameba/bin/ameba.cr -- || true

build:
	shards build --release

release:
	@echo "release: not wired up yet (would tag, build, upload)"
