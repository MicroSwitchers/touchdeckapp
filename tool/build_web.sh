#!/usr/bin/env bash
# Builds the web app for GitHub Pages into build/web.
set -euo pipefail
cd "$(dirname "$0")/.."

# MSYS_NO_PATHCONV stops Git Bash on Windows rewriting the base path.
MSYS_NO_PATHCONV=1 flutter build web --release --no-wasm-dry-run --base-href /touchdeckapp/

out=build/web
cp tool/service_worker.js "$out/flutter_service_worker.js"
# Flutter gives its worker a new address in every build, which would reinstall
# it each time. Ours only changes when its own code does.
sed -i -E 's/serviceWorkerVersion: "[0-9]+"/serviceWorkerVersion: "tapdeck"/' "$out/flutter_bootstrap.js"
# The page compares this with version.json to notice a newer release.
version=$(sed -nE 's/^version: *([^ +]+).*/\1/p' pubspec.yaml | tr -d '\r')
sed -i "s/TAPDECK_VERSION/$version/" "$out/index.html"
# A new address per version, or a browser may reuse the old code from memory.
sed -i "s/\"mainJsPath\":\"main.dart.js\"/\"mainJsPath\":\"main.dart.js?v=$version\"/" "$out/flutter_bootstrap.js"

grep -q 'serviceWorkerVersion: "tapdeck"' "$out/flutter_bootstrap.js" &&
  grep -q "main.dart.js?v=$version" "$out/flutter_bootstrap.js" &&
  grep -q "RUNNING = '$version'" "$out/index.html" &&
  grep -q "\"version\":\"$version\"" "$out/version.json" ||
  { echo "Build not usable: Flutter's templates have changed." >&2; exit 1; }
touch "$out/.nojekyll"
echo "Ready to publish: $out ($version)"
