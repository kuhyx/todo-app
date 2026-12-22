#!/bin/bash
# Builds the public browser version into build/site (~/src/utils/site_app).
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
flutter build web --release --no-wasm-dry-run --csp --no-web-resources-cdn --no-source-maps \
    --base-href "${SITE_BASE:-/apps/todo/}" --dart-define=SITE_APP=true \
    -o build/site

# The stock page says "A new Flutter project.". Only the public build is
# rewritten, so the desktop app keeps its own window name.
sed -i \
    -e 's|<title>todo</title>|<title>Todo: notes and tasks</title>|' \
    -e 's|A new Flutter project\.|Notes and tasks with templates, filters and attachments, kept in your own browser. No account.|' \
    build/site/index.html build/site/manifest.json
sed -i 's|"name": "todo"|"name": "Todo: notes and tasks"|' build/site/manifest.json

# --no-source-maps still ships flutter.js.map, and the publisher refuses maps.
find build/site -name '*.map' -delete
