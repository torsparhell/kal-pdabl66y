#!/bin/bash
# Prøver regnereglene i Mat (Mat/Regler.swift og Mat/Modell.swift) uten Xcode, skjerm eller nett: mat-ios/tester/kjor.sh
# Virker på Mac og Linux med swiftc. 22.12.2026.
set -euo pipefail
cd "$(dirname "$0")/.."
UT=$(mktemp -d); trap 'rm -rf "$UT"' EXIT
swiftc -swift-version 5 Mat/Modell.swift Mat/Regler.swift tester/main.swift -o "$UT/prov"
TZ=Europe/Oslo "$UT/prov"
