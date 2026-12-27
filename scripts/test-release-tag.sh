#!/usr/bin/env bash
set -euo pipefail

validator="$PWD/scripts/validate-release-tag.sh"
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
cd "$repo"
git init -q -b main
git config user.name fbrcm
git config user.email test@example.invalid
git config commit.gpgsign false
git config tag.gpgsign false
git commit -qm initial --allow-empty

expect_rejection() {
  if bash "$validator" "$1" main 2>/dev/null; then
    echo "Unexpectedly accepted $1" >&2
    exit 1
  fi
}

git tag -a v1.0.0-rc.1 -m candidate
bash "$validator" v1.0.0-rc.1 main
for tag in v0.0.0 v1.0.0 v1.2.3-0.dev.01a+build.01; do
  git tag "$tag"
  bash "$validator" "$tag" main
done
for tag in v1 v1.2 1.2.3 v01.0.0 v0.01.0 v1.2.03 v1.2.3-01 v1.2.3-rc.01 v1.2.3-.rc v1.2.3+; do
  git tag "$tag"
  expect_rejection "$tag"
done
expect_rejection v9.9.9
git switch -qc feature
git commit -qm feature --allow-empty
git tag v2.0.0
expect_rejection v2.0.0
expect_rejection v1.0.0
git switch -q main
git commit -qm next --allow-empty
git checkout -q --detach v1.0.0
bash "$validator" v1.0.0 main
