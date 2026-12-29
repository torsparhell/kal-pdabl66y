#!/bin/bash
# Kompilerer og kjører testene på iPhone Duo-simulatoren i $SIM. Uten argument: bare enhetstestene. Bildene havner i bilder/.
cd "$(dirname "$0")"; export TEST_RUNNER_BILDER="$PWD/bilder"; HVA=("$@"); [ $# -gt 0 ] || HVA=(-only-testing:AboTester)
exec xcodebuild test -project Abo.xcodeproj -scheme Abo -configuration Debug -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath .bygg -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 60 -maximum-test-execution-time-allowance 120 "${HVA[@]}" 2>&1
