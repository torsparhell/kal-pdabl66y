#!/bin/bash
# Trenger `npm ci` i hjem-rn.
set -euo pipefail
cd "$(dirname "$0")/../.."; UT=$(mktemp -d); trap 'rm -rf "$UT"' EXIT
npx tsc telefon/prove/prove.ts --outDir "$UT" --rootDir . --module commonjs --moduleResolution node10 --ignoreDeprecations 6.0 --target es2023 --lib es2023,dom --strict --skipLibCheck --jsx react-jsx --ignoreConfig 2>&1 | grep "telefon/" || true
node "$UT/telefon/prove/prove.js"
