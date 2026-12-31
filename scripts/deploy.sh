#!/bin/bash

# ============================================================================
# Deploy the note store behind the todoImplementer board, then prove it is live.
#
#   scripts/deploy.sh                 # the one target: mcp
#   scripts/deploy.sh mcp             # the same
#
#   mcp      frozen binary + todo-mcp.service (mcp/install.sh), restart, then a
#            real initialize + list_tasks against :8735 (mcp/verify_mcp.py).
#
# The Todo app itself is retired (kuhy, 2026-12-31): its notes are the Notes page
# of todoImplementer now, so nothing here builds it for the phone or the desktop.
#
# Nothing live runs from ~/src/todo (the MCP is a frozen binary), but a run from
# anywhere else than ~/src/todo (the board runs it in its worktree) fast-forwards
# ~/src/todo, checks it now holds this commit, and re-executes from there. A pull
# blocked by kuhy's own edits fails with git's message, which the board recognises
# and reports.
# ============================================================================

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT
readonly CHECKOUT="${TODO_CHECKOUT:-${HOME}/src/todo}"
readonly MCP_UNIT="todo-mcp.service"
readonly MCP_URL="http://127.0.0.1:8735/mcp"
readonly MCP_TOKEN="${HOME}/.config/todo-mcp-client/token"
readonly CAPPED="${HOME}/.claude/scripts/capped.sh"
# The build queue answers 75 when a build did not start because others go first.
readonly QUEUED=75
readonly QUEUE_WAIT_SECS="${TODO_QUEUE_WAIT_SECS:-3600}"
readonly QUEUE_PAUSE_SECS="${TODO_QUEUE_PAUSE_SECS:-5}"

FAILED=()

say() { echo "[deploy:$1] $2"; }
fail() {
    echo "[deploy:$1] FAIL: $2" >&2
    FAILED+=("$1")
}

# pubspec `version: 1.0.77+1` -> `1.0.77` (the +build part is CI's).
pubspec_version() {
    sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' "$ROOT/pubspec.yaml"
}

# Builds run under the shared resource cap when it exists on this machine. The
# cap's 60 s are for the build: a queued one gives up after 10 s, keeps its place
# in the queue, and is asked again here, outside the cap.
heavy() {
    local rc until=$((SECONDS + QUEUE_WAIT_SECS))
    local -a cmd=("$@")
    [[ ! -x "$CAPPED" ]] ||
        cmd=(env CAP_MEM=4G CAP_CPU_PCT=20 TODOIMPL_BUILD_CAP=10 "$CAPPED" "$@")
    while :; do
        rc=0
        "${cmd[@]}" || rc=$?
        ((rc == QUEUED && SECONDS < until)) || return "$rc"
        sleep "$QUEUE_PAUSE_SECS"
    done
}

mcp_pid() { systemctl --user show -p MainPID --value "$MCP_UNIT" 2>/dev/null || echo 0; }

deploy_mcp() {
    local old_pid new_pid out stage
    old_pid="$(mcp_pid)"
    # One capped scope per stage: all in one ran past the cap's 60 s and was killed.
    while IFS= read -r stage; do
        heavy "$ROOT/mcp/install.sh" "$stage" </dev/null ||
            { fail mcp "mcp/install.sh $stage failed"; return; }
    done < <("$ROOT/mcp/install.sh" --list)
    # install.sh only restarts a running unit; make sure it is enabled + up.
    systemctl --user enable --now "$MCP_UNIT" >/dev/null 2>&1 ||
        { fail mcp "cannot start $MCP_UNIT"; return; }
    systemctl --user is-active --quiet "$MCP_UNIT" ||
        { fail mcp "$MCP_UNIT not active"; return; }
    new_pid="$(mcp_pid)"
    if [[ "$new_pid" == 0 || "$new_pid" == "$old_pid" ]]; then
        fail mcp "$MCP_UNIT was not restarted (pid $old_pid -> $new_pid)"
        return
    fi
    [[ -s "$MCP_TOKEN" ]] || { fail mcp "no client token at $MCP_TOKEN"; return; }
    out="$(python3 "$ROOT/mcp/verify_mcp.py" "$MCP_URL" \
        --token-file "$MCP_TOKEN" --wait 90 2>&1)" ||
        { fail mcp "live check: $out"; return; }
    say mcp "ok: pid $new_pid, ${out//$'\n'/, }"
}

# Deploy from kuhy's main checkout, never from a worktree (see header).
run_from_checkout() {
    local here want have
    here="$(realpath -m -- "$ROOT")"
    [[ $here == "$(realpath -m -- "$CHECKOUT")" ]] && return 0
    want="$(git -C "$ROOT" rev-parse HEAD)"
    echo "[deploy] running from $CHECKOUT, not $here"
    git -C "$CHECKOUT" pull --ff-only
    have="$(git -C "$CHECKOUT" rev-parse HEAD)"
    if [[ $have != "$want" ]]; then
        echo "[deploy] FAILED: $CHECKOUT is at $have after the pull, not $want" >&2
        exit 1
    fi
    exec "$CHECKOUT/scripts/deploy.sh" "$@"
}

main() {
    local targets=("$@") t
    ((${#targets[@]})) || targets=(mcp)
    for t in "${targets[@]}"; do
        case "$t" in
            mcp) deploy_mcp ;;
            *) echo "usage: $0 [mcp]" >&2; exit 2 ;;
        esac
    done
    if ((${#FAILED[@]})); then
        echo "[deploy] FAILED: ${FAILED[*]}" >&2
        exit 1
    fi
    echo "[deploy] all healthy: ${targets[*]} at $(pubspec_version)"
}

run_from_checkout "$@"
main "$@"
