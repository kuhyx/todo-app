#!/bin/bash
# Print the gate as separate commands, one per line (CLAUDE.md `gate-steps`, read
# by the todoImplementer no-limit runner, T2676): each line runs as its own step
# under a 60 s cut. The whole suite as one step (`scripts/test_suite.sh`, all
# parts back to back) took 112 s on a busy host and was cut at 60 s
# (perf.slowstep, todo-app:slow-nolimit-gate). One part of 10 is ~13 test files;
# 6 parts of ~22 still saw one cut at 55 s at load 35 to 45, when the shared
# cores starve the compile.
set -euo pipefail
parts="${TEST_PARTS:-10}"
for ((k = 1; k <= parts; k++)); do echo "TEST_PARTS=$parts TEST_PART=$k scripts/test_suite.sh"; done
