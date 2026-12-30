#!/bin/bash

# ============================================================================
# Build the desktop app (web bundle + wrapper) in stages that each stay well
# under a minute, so a build under capped.sh is never killed half way.
#
#   scripts/build_desktop.sh              # every stage that is out of date
#   scripts/build_desktop.sh app world    # only these, in this order
#   scripts/build_desktop.sh --list       # the stage names, in build order
#
# `flutter build web` compiles the whole app in one ~3 min step that keeps
# nothing when it is stopped. Here Flutter builds only a placeholder app, which
# gives the real assets, index.html and bootstrap; the app itself goes through
# dart2js's own stages, with the compiler flags Flutter used for the
# placeholder and the -O4 of a release build. Its sources are compiled in four
# parts, as 99 % of them are packages that only change with pubspec.lock.
#
#   sdk       Flutter's own web compiler, downloaded once per Flutter version
#   deps      flutter pub get
#   shell     flutter build web of the placeholder; its log holds the flags
#   widgets   Flutter up to its widgets library -> widgets.dill
#   flutter   the rest of Flutter, on top of that -> flutter.dill
#   packages  the packages the app imports, on top of that -> packages.dill
#   app       lib/, on top of that -> app.dill (complete)
#   world, infer, codegen0, codegen1, emit    app.dill -> main.dart.js
#   assemble  shell + main.dart.js -> build/web
#   wrapper   bin/todo_desktop.dart -> build/cli
#
# A stage is skipped while the hash of what it is built from is unchanged.
# ============================================================================

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly ROOT
readonly OUT="$ROOT/build/web_stages"
VERSION="$(sed -n 's/^version:[[:space:]]*\([^+[:space:]]*\).*/\1/p' "$ROOT/pubspec.yaml")"
readonly VERSION
readonly STAGES=(sdk deps shell widgets flutter packages app world infer codegen0 codegen1 emit assemble wrapper)

die() { echo "[build_desktop] FAIL: $1" >&2; exit 1; }

# Hash of the names and contents of every file under the given paths.
hash_of() {
    (cd "$ROOT" && find "$@" -type f -print0 | LC_ALL=C sort -z |
        xargs -0 sha256sum | sha256sum | cut -d' ' -f1)
}

key_of() {
    case "$1" in
        # Without the version: every commit bumps it, and only app onwards and
        # version.json use it, so everything before is kept between commits.
        flutter) echo "$(hash_of pubspec.lock scripts/build_desktop.sh scripts/build_desktop_inputs.py)" \
            "$(grep -v '^version:' "$ROOT/pubspec.yaml" | sha256sum | cut -d' ' -f1) $(flutter_revision)" ;;
        sdk) flutter_revision ;;
        deps) key_of flutter ;;
        widgets) key_of flutter ;;
        shell) echo "$(key_of flutter) $(hash_of LICENSE web assets)" ;;
        packages) echo "$(key_of flutter) $(inputs imports lib/main.dart | sha256sum | cut -d' ' -f1)" ;;
        wrapper) echo "$(hash_of pubspec.yaml pubspec.lock bin lib) $(flutter_revision)" ;;
        *) echo "$(key_of shell) $(hash_of pubspec.yaml lib)" ;;
    esac
}

inputs() { (cd "$ROOT" && python3 scripts/build_desktop_inputs.py "$@"); }

flutter_revision() {
    git -C "$(dirname "$(readlink -f "$(command -v flutter)")")" rev-parse HEAD 2>/dev/null ||
        flutter --version --machine | sha256sum | cut -d' ' -f1
}

# Sets DART2JS to Flutter's own compile command, without the parts that differ
# per stage, and ENTRY_DIR to where it generated the placeholder's main.dart.
read_flutter_command() {
    local line word skip=0
    local -a words
    line="$(sed -n 's/^.*executing: \(.* compile js .* --cfe-only .*\)$/\1/p' "$OUT/shell.log" | head -n 1)"
    [[ -n "$line" ]] || die "no dart2js command in $OUT/shell.log (did Flutter change its log?)"
    read -ra words <<<"$line"
    ENTRY_DIR="$(dirname "${words[-1]}")"
    DART2JS=()
    for word in "${words[@]:0:${#words[@]}-1}"; do
        if ((skip)); then skip=0; continue; fi
        case "$word" in
            -o) skip=1 ;;
            -DFLUTTER_BUILD_NAME=*) DART2JS+=("-DFLUTTER_BUILD_NAME=$VERSION") ;;
            -O? | --cfe-only | --packages=*) ;;
            *) DART2JS+=("$word") ;;
        esac
    done
    DART2JS+=(-O4)
}

# A project of its own under $OUT that Flutter bundles like the app: same
# pubspec, web/ and package versions, but an empty main() and a dependency graph
# cut down to the packages that ship assets. Without the web plugins there is no
# plugin registrant importing all of Flutter, which alone took over 45 s.
make_placeholder() {
    local dir="$OUT/placeholder"
    rm -rf "$dir"
    mkdir -p "$dir/lib" "$dir/.dart_tool"
    cp -R LICENSE web assets pubspec.yaml pubspec.lock "$dir/" &&
        cp .dart_tool/package_config.json "$dir/.dart_tool/" || return 1
    echo 'void main() {}' >"$dir/lib/main.dart"
    inputs graph "$dir/.dart_tool/package_graph.json"
}

stage_sdk() { flutter precache --web; }

# Also writes the app's real plugin registrant, .dart_tool/dartpad/.
stage_deps() { flutter pub get; }

stage_shell() {
    make_placeholder || return 1
    # Icon fonts stay whole: Flutter would shrink them to the placeholder's
    # icons, i.e. none. They are read from localhost, so size hardly matters.
    local rc=0
    (cd "$OUT/placeholder" && flutter build web --release --no-pub --no-wasm-dry-run \
        --no-tree-shake-icons -O1 -v -o "$OUT/shell") >"$OUT/shell.log" 2>&1 || rc=$?
    ((rc == 0)) || { tail -n 20 "$OUT/shell.log" >&2; return "$rc"; }
    read_flutter_command
    # Flutter's generated main.dart starts package:todo/main.dart: the
    # placeholder's there, the app's when compiled with the app's packages.
    grep -q "^import 'package:todo/main.dart' as entrypoint;" "$ENTRY_DIR/main.dart" ||
        die "Flutter's generated main.dart does not start package:todo/main.dart"
    mkdir -p "$OUT/entry"
    cp "$ENTRY_DIR/main.dart" .dart_tool/dartpad/web_plugin_registrant.dart "$OUT/entry/"
}

# compile_dart NAME ENTRY [DILL]: ENTRY and all it imports -> NAME.dill, taking
# what DILL already holds from there.
compile_dart() {
    "${DART2JS[@]}" --packages="$ROOT/.dart_tool/package_config.json" --cfe-only \
        --sources="$2" ${3:+--dill-dependencies="$3"} -o "$OUT/$1.dill" "$2"
}
stage_widgets() {
    printf "import 'package:flutter/widgets.dart';\nvoid main() {}\n" >"$OUT/widgets.dart"
    compile_dart widgets "$OUT/widgets.dart"
}
stage_flutter() {
    printf "import 'package:flutter/%s.dart';\n" cupertino material >"$OUT/flutter.dart"
    printf "import 'package:%s/%s.dart';\n" flutter_localizations{,} flutter_web_plugins{,} \
        >>"$OUT/flutter.dart"
    echo 'void main() {}' >>"$OUT/flutter.dart"
    compile_dart flutter "$OUT/flutter.dart" "$OUT/widgets.dill"
}
stage_packages() {
    inputs imports lib/main.dart "$OUT/entry/web_plugin_registrant.dart" >"$OUT/packages.dart" &&
        compile_dart packages "$OUT/packages.dart" "$OUT/flutter.dill"
}
stage_app() { compile_dart app "$OUT/entry/main.dart" "$OUT/packages.dill"; }

# The data stages append their own file name to -o; emit reads those files
# from the directory main.dart.js goes to.
stage_world() { "${DART2JS[@]}" --stage=closed-world -o "$OUT/" "$OUT/app.dill"; }
stage_infer() { "${DART2JS[@]}" --stage=global-inference -o "$OUT/" "$OUT/app.dill"; }
codegen_shard() {
    "${DART2JS[@]}" --stage=codegen --codegen-shard="$1" --codegen-shards=2 -o "$OUT/" "$OUT/app.dill"
}
stage_codegen0() { codegen_shard 0; }
stage_codegen1() { codegen_shard 1; }
stage_emit() {
    "${DART2JS[@]}" --stage=emit-js --codegen-shards=2 -o "$OUT/main.dart.js" "$OUT/app.dill"
}

stage_assemble() {
    rm -rf "$ROOT/build/web"
    cp -R "$OUT/shell" "$ROOT/build/web" &&
        cp "$OUT/main.dart.js" "$ROOT/build/web/main.dart.js" &&
        sed -i "s/\"version\":\"[^\"]*\"/\"version\":\"$VERSION\"/" "$ROOT/build/web/version.json"
}

# AOT-compiled so the installed package needs no Dart SDK at run time.
# `dart build cli`, not `dart compile exe`: the package pulls in dependencies
# with native build hooks (sqlite3, objective_c), which `dart compile` refuses
# to handle even though the wrapper itself uses none of them.
# --target is required since bin/ also holds the todo_note CLI: with two
# entry points `dart build cli` refuses to guess and the install aborts.
stage_wrapper() {
    rm -rf "$ROOT/build/cli"
    dart build cli -t "$ROOT/bin/todo_desktop.dart" -o "$ROOT/build/cli"
}

run_stage() {
    local stage="$1" key marker="$OUT/$1.key" started=$SECONDS previous="" rc=0
    key="$(key_of "$stage")"
    if [[ "$(cat "$marker" 2>/dev/null)" == "$key" ]]; then
        echo "[build_desktop] $stage: up to date"
        return
    fi
    # Every stage but the first two and the independent wrapper needs the one
    # before it, built from these same sources.
    case "$stage" in
        sdk | deps | wrapper) ;;
        shell) previous=deps ;;
        widgets) previous=shell ;;
        flutter) previous=widgets ;;
        packages) previous=flutter ;;
        app) previous=packages ;;
        world) previous=app ;;
        infer) previous=world ;;
        codegen0) previous=infer ;;
        codegen1) previous=codegen0 ;;
        emit) previous=codegen1 ;;
        assemble) previous=emit ;;
    esac
    if [[ -n "$previous" ]]; then
        [[ "$(cat "$OUT/$previous.key" 2>/dev/null)" == "$(key_of "$previous")" ]] ||
            die "$stage needs $previous first"
        [[ $stage == shell ]] || read_flutter_command
    fi
    rm -f "$marker"
    "stage_$stage" || rc=$?
    # 75: the build queue is full and nothing ran yet; deploy.sh asks again.
    ((rc != 75)) || exit 75
    ((rc == 0)) || die "$stage"
    # Taken before the build, so an edit made during it triggers a rebuild.
    echo "$key" >"$marker"
    echo "[build_desktop] $stage: built in $((SECONDS - started)) s"
}

main() {
    local stage
    if [[ "${1:-}" == --list ]]; then printf '%s\n' "${STAGES[@]}"; return; fi
    (($#)) || set -- "${STAGES[@]}"
    for stage in "$@"; do
        [[ " ${STAGES[*]} " == *" $stage "* ]] || die "unknown stage '$stage' (one of: ${STAGES[*]})"
    done
    mkdir -p "$OUT"
    cd "$ROOT"
    for stage in "$@"; do run_stage "$stage"; done
}

main "$@"
