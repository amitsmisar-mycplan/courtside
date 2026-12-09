#!/usr/bin/env bash
# Runs the full test suite on Mac Catalyst (decision 0040). The Mac build signs to run locally (ad hoc),
# so it needs no team or account. It runs sandboxed in the Mac build's container (maccatalyst.com.awave.courtside),
# which is also the Mac build's library: tests run beside any games imported there (decision 0040, known limit).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
xcodebuild -project Courtside/Courtside.xcodeproj -scheme Courtside -destination 'platform=macOS,variant=Mac Catalyst' test "$@"
