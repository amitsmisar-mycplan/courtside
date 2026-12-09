#!/usr/bin/env bash
# Runs the full test suite on Mac Catalyst (decision 0040). The Mac build signs to run locally (ad hoc),
# so it needs no team or account. It runs sandboxed in the app's own container, which is the founder's Mac library.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
xcodebuild -project Courtside/Courtside.xcodeproj -scheme Courtside -destination 'platform=macOS,variant=Mac Catalyst' test "$@"
