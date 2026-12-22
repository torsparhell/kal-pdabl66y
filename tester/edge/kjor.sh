#!/bin/bash
# Testene av Edge-funksjonene. Kjører hvor som helst med Deno (tester/edge/kjor.sh), uten nett og uten nøkler.
set -euo pipefail
cd "$(dirname "$0")"
export TESTER_TMP=$(mktemp -d); trap 'rm -rf "$TESTER_TMP"' EXIT
export DENO_DIR="${DENO_DIR:-$TESTER_TMP/deno}" TZ=UTC NO_COLOR=1   # Supabase kjører i UTC
"${DENO:-deno}" test --no-lock --no-check --no-remote --no-npm --allow-env --allow-read="$PWD/../..,$TESTER_TMP" --allow-write="$TESTER_TMP" "$@" .
