#!/bin/bash
# The whole suite as PARTS back-to-back `flutter test` calls (default 4), so no
# single call holds a build slot anywhere near 60 s.
# Why: the suite is ~180 CPU-seconds spread flat over 129 files (no hot spot;
# real waits are wall time, not CPU). One call took 24 to 29 s on an idle host
# but 65 to 70 s on a busy one, where the build-lock shim runs it at nice 39.
# Run side by side, shards were worse (100 s: each re-compiles the app and they
# fight for the same cores). Run one after another, each part is a quarter of the
# work and holds one slot at a time.
# What does cut CPU is `--no-pub
# --no-test-assets`: one real test file cost 10.4 CPU-s without them and 4.5
# with them (`pub get` and the asset bundle run on every call otherwise). So
# `pub get` runs once here and each part skips both.
# The seconds printed are HOLD seconds: from the call's first output, which
# comes once the shim has granted the slot, to its exit. Time spent queued for
# a slot behind other builds is printed apart as "queued"; it is not a hold.
# Usage: scripts/test_suite.sh [extra flutter test args]; env TEST_PARTS=4, and
# TEST_PART=k (1-based) runs part k only. All parts together take well over 60 s
# on a busy host, so the no-limit runner's gate (one 60 s cut per step) runs them
# one step each: scripts/gate_steps.sh prints those steps (CLAUDE.md gate-steps).
# Fails if a part fails or its hold takes 60 s or more.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
parts="${TEST_PARTS:-4}"
# Test processes per call. 12 peaked above the 2 GiB the capped.sh scope gives a job
# and was OOM-killed (exit 143) within 3 s; each flutter_tester takes ~150 MB.
# If the compiler (dart:frontend_server) itself balloons or hangs, a crashed earlier
# run left build/test_cache corrupt: `rm -rf build/test_cache` and run again.
jobs="${TEST_JOBS:-3}"
log="$(mktemp)"
trap 'rm -f "$log" "$log.idle"' EXIT
mkfifo "$log.idle"
exec 7<>"$log.idle" # nothing is ever written: `read -t` on it is a timed pause
rc=0
slowest=0
# Parts are lists of FILES, dealt round-robin. `--total-shards` would not do:
# it splits test cases, so every part still loaded all 129 files, and loading
# (compile plus one flutter_tester per file) is most of the cost.
mapfile -t all_tests < <(find test -name '*_test.dart' | LC_ALL=C sort)
first=0
last=$((parts - 1))
if [[ -n "${TEST_PART:-}" ]]; then
    ((TEST_PART >= 1 && TEST_PART <= parts)) || { echo "TEST_PART=$TEST_PART is not in 1..$parts"; exit 2; }
    first=$((TEST_PART - 1))
    last=$first
fi
flutter pub get >/dev/null 2>&1 || { echo "flutter pub get failed"; exit 1; }
for ((i = first; i <= last; i++)); do
    # --no-test-assets needs build/unit_test_assets, which only a call without it
    # writes: a fresh checkout builds it once (widget tests fail on ink_sparkle.frag
    # "not found" otherwise).
    assets=(--no-test-assets)
    [[ -d build/unit_test_assets ]] || assets=()
    start=$(date +%s)
    held=""
    files=()
    for ((j = i; j < ${#all_tests[@]}; j += parts)); do files+=("${all_tests[j]}"); done
    flutter test --no-pub "${assets[@]}" --reporter=compact --concurrency="$jobs" \
        "$@" "${files[@]}" >"$log" 2>&1 &
    pid=$!
    ticks=0
    while kill -0 "$pid" 2>/dev/null; do
        if [[ -z "$held" ]] && grep -qv '^buildlock' "$log"; then held=$(date +%s); fi
        read -r -t 0.3 -u 7 || true
        # A line every ~10 s: the gate cuts a step that prints nothing for a while.
        # It carries the call's last status, so a cut part shows where it stood.
        ((++ticks % 33 == 0)) && echo "  part $((i + 1))/$parts running, $(($(date +%s) - start))s: $(tr '\r' '\n' <"$log" | grep -v '^ *$' | tail -n 1 | cut -c1-120)"
    done
    wait "$pid" || { rc=1; tr '\r' '\n' <"$log" | tail -n 40; }
    end=$(date +%s)
    [[ -n "$held" ]] || held=$start
    hold=$((end - held))
    tr '\r' '\n' <"$log" | grep -E 'All tests passed|Some tests failed' | tail -n 1 | sed 's/ \+$//'
    echo "test suite part $((i + 1))/$parts: hold ${hold}s, queued $((held - start))s (limit 60s)"
    ((hold > slowest)) && slowest=$hold
done
echo "test suite: slowest hold ${slowest}s"
((slowest < 60)) || rc=1
exit $rc
