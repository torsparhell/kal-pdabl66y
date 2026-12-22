#!/bin/bash
# Prøver regnereglene i Løft (Loft/Regler.swift og Loft/Modell.swift) uten Xcode, skjerm eller nett: loft-ios/tester/kjor.sh
# Virker på Mac og Linux med swiftc. 22.12.2026.
set -euo pipefail
cd "$(dirname "$0")/.."
UT=$(mktemp -d); trap 'rm -rf "$UT"' EXIT
swiftc -swift-version 5 Loft/Modell.swift Loft/Regler.swift tester/main.swift -o "$UT/prov"
TZ=Europe/Oslo "$UT/prov"
