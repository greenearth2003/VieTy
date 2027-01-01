#!/bin/bash
# Prints version=X.Y.Z from VERSION. With MUST_BE_NEW=true it fails if that version was released from another commit.
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(cat VERSION)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "::error file=VERSION::'$version' is not X.Y.Z" >&2; exit 1; }

if [[ "${MUST_BE_NEW:-false}" == true ]]; then
  released="$(gh api "repos/$GITHUB_REPOSITORY/git/matching-refs/tags/v$version" \
    --jq ".[] | select(.ref == \"refs/tags/v$version\") | .object.sha")"
  if [[ -n "$released" && "$released" != "${GITHUB_SHA:-}" ]]; then
    echo "::error file=VERSION::v$version is already released. Raise VERSION on main first." >&2
    exit 1
  fi
fi
echo "version=$version"
