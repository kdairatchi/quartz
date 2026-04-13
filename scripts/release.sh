#!/usr/bin/env bash
# release.sh — tag a new quartz release and tail the release workflow.
#
# Usage: scripts/release.sh <version>
#   version: semver, with or without leading 'v'. Example: 0.2.0 or v0.2.0.
#
# Refuses on: dirty tree, non-main branch, pre-existing tag, mismatched shard.yml.
# Does not mutate remote state beyond `git push` of the tag.

set -euo pipefail

die() { printf 'release: %s\n' "$*" >&2; exit 1; }

[ "$#" -eq 1 ] || die "usage: $0 <version>"

raw="$1"
version="${raw#v}"
tag="v${version}"

case "$version" in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) die "version must be semver (got: $version)";;
esac

repo_root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not in a git repo"
cd "$repo_root"

branch="$(git rev-parse --abbrev-ref HEAD)"
[ "$branch" = "main" ] || die "must be on main (current: $branch)"

if ! git diff --quiet --ignore-submodules HEAD || [ -n "$(git status --porcelain)" ]; then
  die "tree is dirty; commit or stash first"
fi

if git rev-parse --verify --quiet "refs/tags/${tag}" >/dev/null; then
  die "tag ${tag} already exists"
fi

shard_version="$(awk '/^version:/{print $2; exit}' shard.yml)"
[ "$shard_version" = "$version" ] || die "shard.yml version ($shard_version) != $version; update shard.yml first"

git fetch --tags origin main >/dev/null 2>&1 || true

local_sha="$(git rev-parse HEAD)"
remote_sha="$(git rev-parse origin/main 2>/dev/null || echo '')"
if [ -n "$remote_sha" ] && [ "$local_sha" != "$remote_sha" ]; then
  die "local main ($local_sha) != origin/main ($remote_sha); push or pull first"
fi

printf 'release: tagging %s at %s\n' "$tag" "$local_sha"
git tag -a "$tag" -m "quartz ${tag}"
git push origin "$tag"

if command -v gh >/dev/null 2>&1; then
  printf 'release: waiting for workflow run...\n'
  sleep 3
  run_id="$(gh run list --workflow=release.yml --limit 1 --json databaseId -q '.[0].databaseId' 2>/dev/null || true)"
  if [ -n "$run_id" ]; then
    gh run watch "$run_id" --exit-status || die "release workflow failed (run $run_id)"
    gh run view "$run_id"
  else
    printf 'release: no workflow run found yet; check gh run list\n'
  fi
else
  printf 'release: gh not installed; skipping workflow tail\n'
fi
