#!/usr/bin/env bash
set -euo pipefail

tag=${1:?expected a release tag}
branch=${2:?expected a release branch}
number='(0|[1-9][0-9]*)'
identifier="($number|[0-9]*[A-Za-z-][0-9A-Za-z-]*)"
pattern="^v$number[.]$number[.]$number(-$identifier([.]$identifier)*)?([+][0-9A-Za-z-]+([.][0-9A-Za-z-]+)*)?$"
if ! [[ $tag =~ $pattern ]]; then
  echo "Invalid release tag $tag" >&2
  exit 1
fi

commit=$(git rev-parse --verify "refs/tags/$tag^{commit}")
if [[ $commit != "$(git rev-parse HEAD)" ]] || ! git merge-base --is-ancestor "$commit" "$branch"; then
  echo "Release tag $tag must point to HEAD and belong to $branch" >&2
  exit 1
fi
