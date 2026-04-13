.PHONY: spec lint flaw check build release version tag changelog

VERSION := $(shell awk '/^version:/{print $$2; exit}' shard.yml)

spec:
	crystal spec

lint:
	./lib/ameba/bin/ameba src/ spec/

flaw:
	flaw scan . --baseline .flaw-baseline.json --fail-on high

check: spec lint flaw

build:
	shards build --release

version:
	@echo $(VERSION)

tag:
	@./scripts/release.sh $(VERSION)

changelog:
	@if command -v git-cliff >/dev/null 2>&1; then \
		git-cliff --output CHANGELOG.md; \
	else \
		echo "git-cliff not installed; falling back to git log --oneline"; \
		git log --oneline --no-decorate; \
	fi

release:
	@echo "release: push a 'v*' tag (see 'make tag') to trigger .github/workflows/release.yml"
