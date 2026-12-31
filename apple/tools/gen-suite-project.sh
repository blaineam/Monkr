#!/bin/sh
# Generates Monkr.xcodeproj with the Miller Suite layer. Needs the private package, registry and Apple root
# (see project.suite.yml). Refuses to run without them so a Suite build is never half-configured.
set -eu
cd "$(dirname "$0")/.."
for v in MILLER_SUITE_PATH MILLER_SUITE_REGISTRY MILLER_SUITE_ROOT_CERT; do
  eval "val=\${$v:-}"; [ -n "$val" ] || { echo "set $v (see project.suite.yml)" >&2; exit 1; }
  [ -e "$val" ] || { echo "$v does not exist: $val" >&2; exit 1; }
done
[ -e "$MILLER_SUITE_PATH/Sources/MillerSuite/Showcase/ShowcaseView.swift" ] || { echo "MILLER_SUITE_PATH is older than the showcase paywall (see project.suite.yml)" >&2; exit 1; }
grep -q '"com.blainemiller.Monkr"' "$MILLER_SUITE_REGISTRY" || { echo "the registry does not list com.blainemiller.Monkr, so no Suite plan would unlock it" >&2; exit 1; }
mkdir -p .suite-inputs
cp "$MILLER_SUITE_REGISTRY" .suite-inputs/MillerSuiteRegistry.json
cp "$MILLER_SUITE_ROOT_CERT" .suite-inputs/AppleRootCA-G3.cer
exec xcodegen generate --spec project.suite.yml
