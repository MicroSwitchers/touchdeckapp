#!/usr/bin/env bash
# Builds the web app for GitHub Pages into build/web.
set -euo pipefail
cd "$(dirname "$0")/.."

# MSYS_NO_PATHCONV stops Git Bash on Windows rewriting the base path.
MSYS_NO_PATHCONV=1 flutter build web --release --no-wasm-dry-run --base-href /touchdeckapp/

# Flutter's service worker looks files up relative to the domain root, so under
# /touchdeckapp/ it would cache nothing. Strip that prefix in its fetch handler.
sw=build/web/flutter_service_worker.js
sed -i "/^self.addEventListener(\"fetch\"/,/^});/ s|^  var key = event.request.url.substring(origin.length + 1);|&\n  if (key.startsWith('touchdeckapp/')) key = key.substring('touchdeckapp/'.length);|" "$sw"
if [ "$(grep -c "startsWith('touchdeckapp/')" "$sw")" != 1 ]; then
  echo "The service worker was not patched: Flutter's template has changed." >&2
  exit 1
fi
touch build/web/.nojekyll
echo "Ready to publish: build/web"
