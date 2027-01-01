#!/bin/bash
# Source checks and all tests. Arguments go to `swift test`, for example -c release or --filter.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/scripts/check-sources.sh"
"$ROOT/scripts/swiftw" test "$@"
