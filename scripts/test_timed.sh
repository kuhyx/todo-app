#!/bin/bash
# Time the full test suite and print the seconds per call. Fails when a call
# takes 60 s or more, the cut the gate applies to a step with no activity.
# Where the time goes: the suite is ~180 CPU-seconds over 129 test files with
# no hot spot (compile + flutter_tester start-up + the tests). One `flutter test`
# took 24 to 29 s on an idle host and 65 to 70 s on a busy one (the build-lock
# shim runs it at nice 39), so test_suite.sh runs it as four calls, each a
# quarter of the files, and the gate as ten one-step parts (scripts/gate_steps.sh). Tried and worse: all shards at once (100 s, they fight for
# cores), `--total-shards` (splits test cases: every part still loads all 129
# files, 45 to 75 s each), one aggregate file (serial), --no-track-widget-creation.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
exec scripts/test_suite.sh "$@"
