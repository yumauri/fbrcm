#!/usr/bin/env bash
set -euo pipefail

case "${1:-}" in
  notices)
    unset FBRCM_GOOGLE_OAUTH_CLIENT_ID FBRCM_GOOGLE_OAUTH_CLIENT_SECRET
    ;;
  snapshot)
    export FBRCM_GOOGLE_OAUTH_CLIENT_ID=ci-test-client-id.apps.googleusercontent.com
    export FBRCM_GOOGLE_OAUTH_CLIENT_SECRET=ci-test-client-secret
    ;;
  preflight|publish)
    for name in FBRCM_GOOGLE_OAUTH_CLIENT_ID FBRCM_GOOGLE_OAUTH_CLIENT_SECRET; do
      value="${!name-}"
      if [[ -z "${value//[[:space:]]/}" ]]; then
        echo "Missing release secret $name" >&2
        exit 1
      fi
    done
    ;;
  *) echo "Expected notices, snapshot, preflight or publish" >&2; exit 2 ;;
esac

source_file=internal/builtinoauth/credentials_generated.go
if [[ -e $source_file ]]; then
  echo "Refusing to overwrite $source_file" >&2
  exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; go run ./cmd/genoauthclient -clean' EXIT

case "$1" in
  notices|preflight)
    go run ./cmd/genoauthclient
    go run ./cmd/gennotices -tags fbrcm_google_auth -check
    if [[ $1 == preflight ]]; then
      go build -trimpath -tags=fbrcm_google_auth -o "$tmp/fbrcm" .
      go run ./cmd/genoauthclient -verify "$tmp/fbrcm"
    fi
    ;;
  snapshot)
    goreleaser release --snapshot --clean
    go run ./cmd/genoauthclient -verify dist
    for archive in dist/*.tar.gz dist/*.zip; do
      case "$archive" in
        *.zip) unzip -Z1 "$archive" ;;
        *) tar -tzf "$archive" ;;
      esac | grep -Fx THIRD_PARTY_NOTICES >/dev/null
    done
    ;;
  publish)
    goreleaser release --clean
    ;;
esac
