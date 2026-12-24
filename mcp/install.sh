#!/bin/bash
# Deploy: frozen binary + systemd --user unit; restarts the unit if running.
#
#   mcp/install.sh              # every stage
#   mcp/install.sh kernel exe   # only these, in this order
#   mcp/install.sh --list       # the stage names, in order
#
# In stages so that each stays under capped.sh's 60 s also on a busy PC (all in
# one run did not); scripts/deploy.sh runs them one by one.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT
readonly BIN_DIR="${HOME}/.local/lib/todo-mcp"
readonly UNIT_DIR="${HOME}/.config/systemd/user"
readonly UNIT="todo-mcp.service"
readonly KERNEL="$ROOT/build/todo_mcp.dill"
readonly STAGES=(packages kernel exe unit)

stage_packages() { flutter pub get >/dev/null; }
stage_kernel() {
    mkdir -p "${KERNEL%/*}"
    dart compile kernel mcp/todo_mcp.dart -o "$KERNEL"
}
stage_exe() {
    mkdir -p "$BIN_DIR"
    dart compile exe "$KERNEL" -o "$BIN_DIR/todo_mcp.new"
}
stage_unit() {
    mkdir -p "$UNIT_DIR"
    mv "$BIN_DIR/todo_mcp.new" "$BIN_DIR/todo_mcp"
    install -m 644 "$ROOT/mcp/$UNIT" "$UNIT_DIR/$UNIT"
    systemctl --user daemon-reload
    if systemctl --user is-active --quiet "$UNIT"; then
        systemctl --user restart "$UNIT"
        echo "restarted $UNIT"
    else
        echo "installed; start with: systemctl --user enable --now $UNIT"
    fi
}

main() {
    local stage
    if [[ "${1:-}" == --list ]]; then printf '%s\n' "${STAGES[@]}"; return; fi
    (($#)) || set -- "${STAGES[@]}"
    cd "$ROOT"
    for stage in "$@"; do
        [[ " ${STAGES[*]} " == *" $stage "* ]] ||
            { echo "unknown stage '$stage' (one of: ${STAGES[*]})" >&2; exit 1; }
        "stage_$stage"
    done
}

main "$@"
