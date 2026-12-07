#!/bin/bash
# Time the full test suite and print the seconds. Fails when it takes 60 s or
# more, the cut the gate applies to a step with no activity.
# Where the time goes: the suite is 138 s of work over 128 test files. The
# build-lock shim runs `flutter test` four files wide unless the caller names
# a width, which took 50 to 62 s on a busy host. Eight wide takes about 32 s,
# sixteen about 29 s. Merging files into one aggregate was slower.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
start=$(date +%s)
flutter test --reporter=compact --concurrency=8 "$@"
secs=$(( $(date +%s) - start ))
echo "test suite: ${secs}s (limit 60s)"
[[ $secs -lt 60 ]]
