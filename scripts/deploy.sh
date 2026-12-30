#!/bin/bash

# ============================================================================
# Deploy todo everywhere it runs, then prove each one is live.
#
#   scripts/deploy.sh                 # all targets: mcp desktop phone
#   scripts/deploy.sh mcp desktop     # only the named targets
#
# Targets (each has its own health check; any failure makes the exit non-zero,
# but the remaining targets still deploy so one unplugged phone does not leave
# the desktop on old code):
#   mcp      frozen binary + todo-mcp.service (mcp/install.sh), restart, then a
#            real initialize + list_tasks against :8735 (mcp/verify_mcp.py).
#   desktop  web build + pacman package todo-flutter (install_arch.sh); health
#            = installed package and bundled web version.json match pubspec.
#   phone    release on kuhy's app store; the phone installs it from there, no
#            cable. health = the served shelf lists this commit.
#
# Idempotent: desktop skips the build when the installed version already equals
# pubspec's (every commit bumps the patch version, so an equal version means
# equal code), phone when the store has this commit; the MCP binary is cheap and always rebuilt.
#
# Nothing live runs from ~/src/todo (the MCP is a frozen binary, the desktop
# app lives in /opt/todo), but a run from anywhere else than ~/src/todo (the
# board runs it in its worktree) fast-forwards ~/src/todo, checks it now holds
# this commit, and re-executes from there. A pull blocked by kuhy's own edits
# fails with git's message, which the board recognises and reports.
# ============================================================================

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT
readonly CHECKOUT="${TODO_CHECKOUT:-${HOME}/src/todo}"
readonly APP_ID="dev.kuhy.todo"
readonly MCP_UNIT="todo-mcp.service"
readonly MCP_URL="http://127.0.0.1:8735/mcp"
readonly MCP_TOKEN="${HOME}/.config/todo-mcp-client/token"
readonly CAPPED="${HOME}/.claude/scripts/capped.sh"
readonly WEB_VERSION_JSON="/opt/todo/web/version.json"
# The store's shelf is served by one PC only; from any other one the release runs
# there over ssh (the store CLI works everywhere, but would fill a shelf no phone
# sees).
readonly STORE_HOST="${TODO_STORE_HOST:-desktop}"
readonly STORE_UNIT="dufs-apps-public.service"
readonly STORE_INDEX="https://kuhy-cloud.duckdns.org/apps/public/index.json"
readonly STORE_WAIT_SECS="${TODO_STORE_WAIT_SECS:-1800}"
# "<commit> <unit>" of the release a cut-off run started: a rerun joins it.
readonly RELEASE_MARK="$ROOT/build/phone_release"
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
    # One capped scope per stage, as for the desktop build below.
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

desktop_versions_match() {
    local want="$1" pkg web
    pkg="$(pacman -Q todo-flutter 2>/dev/null | awk '{print $2}')"
    web="$(sed -n 's/.*"version":"\([^"]*\)".*/\1/p' "$WEB_VERSION_JSON" 2>/dev/null)"
    [[ "${pkg%-*}" == "$want" && "$web" == "$want" ]]
}

deploy_desktop() {
    local want
    want="$(pubspec_version)"
    if desktop_versions_match "$want"; then
        say desktop "ok: todo-flutter $want already installed"
        return
    fi
    sudo -n true 2>/dev/null ||
        { fail desktop "sudo needs a password; run: ! $ROOT/install_arch.sh"; return; }
    # One capped scope per stage: the whole build in one ran past capped.sh's
    # 60 s and was killed. A finished stage is kept, so a rerun continues.
    local stage
    while IFS= read -r stage; do
        heavy "$ROOT/scripts/build_desktop.sh" "$stage" </dev/null ||
            { fail desktop "build stage $stage failed"; return; }
    done < <("$ROOT/scripts/build_desktop.sh" --list)
    heavy "$ROOT/install_arch.sh" || { fail desktop "install_arch.sh failed"; return; }
    if desktop_versions_match "$want"; then
        say desktop "ok: todo-flutter $want installed"
    else
        fail desktop "installed version is not $want ($(pacman -Q todo-flutter 2>&1))"
    fi
}

on_store_host() {
    if systemctl --user is-active --quiet "$STORE_UNIT"; then
        bash -c "$1"
    else
        ssh -n -o BatchMode=yes -o ConnectTimeout=10 "$STORE_HOST" "$1"
    fi
}

# The commit of the newest build a phone can fetch ("" when there is none).
store_commit() {
    curl -fsS -m 20 "$STORE_INDEX" | python3 -c '
import json, sys
for app in json.load(sys.stdin)["apps"]:
    if app["package"] == sys.argv[1] and app["versions"]:
        print(app["versions"][0].get("commit") or "")' "$APP_ID"
}

on_store() {
    local got
    got="$(store_commit)" && [[ -n "$got" && "$1" == "$got"* ]]
}

deploy_phone() {
    local head was="" unit="" out deadline rc
    head="$(git -C "$ROOT" rev-parse HEAD)"
    if on_store "$head"; then
        say phone "ok: ${head:0:7} is on the app store already"
        return
    fi
    # The store builds origin's branch, not this checkout.
    if ! git -C "$ROOT" fetch -q origin main ||
        [[ "$(git -C "$ROOT" rev-parse FETCH_HEAD)" != "$head" ]]; then
        fail phone "origin/main is not this commit; push (or pull) first"
        return
    fi
    [[ ! -f "$RELEASE_MARK" ]] || read -r was unit <"$RELEASE_MARK" || true
    if [[ -n "$unit" && "$was" == "$head" ]] &&
        on_store_host "systemctl --user is-active --quiet $unit"; then
        say phone "joining the running release $unit"
    else
        out="$(on_store_host "src=\$HOME/src/app-store; cd \$src && scripts/store.sh release-all $APP_ID --detach" 2>&1)" ||
            { fail phone "the store did not start the release: $out"; return; }
        unit="$(sed -n 's/^started //p' <<<"$out")"
        [[ -n "$unit" ]] || { fail phone "the store named no release: $out"; return; }
        mkdir -p "${RELEASE_MARK%/*}"
        echo "$head $unit" >"$RELEASE_MARK"
        say phone "started $unit (cut off? rerun: it joins this release)"
    fi
    deadline=$((SECONDS + STORE_WAIT_SECS))
    while :; do
        rc=0
        on_store_host "systemctl --user is-active --quiet $unit" || rc=$?
        # 255 is ssh itself (a dropped link), not an answer about the unit.
        ((rc == 0 || rc == 255)) || break
        ((SECONDS < deadline)) ||
            { fail phone "$unit still builds after $STORE_WAIT_SECS s; rerun to wait on"; return; }
        sleep 10
    done
    rm -f "$RELEASE_MARK"
    if on_store "$head"; then
        say phone "ok: ${head:0:7} is on the app store; the phone installs it from there"
    else
        fail phone "release failed: $(on_store_host "tail -n 5 .local/state/app-store/$unit.log" 2>&1)"
    fi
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
    ((${#targets[@]})) || targets=(mcp desktop phone)
    for t in "${targets[@]}"; do
        case "$t" in
            mcp | desktop | phone) "deploy_$t" ;;
            *) echo "usage: $0 [mcp] [desktop] [phone]" >&2; exit 2 ;;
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
