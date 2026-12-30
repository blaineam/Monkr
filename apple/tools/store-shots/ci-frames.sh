#!/usr/bin/env bash
# frame.mjs's pictures as $FRAMED/en-US/<device>/NN-<scene>.png. English is the listing's only language for now.
set -euo pipefail
cd "$(dirname "$0")/../../.."
out="$(mktemp -d)"
node apple/tools/store-shots/frame.mjs store-shots/flat "$out"
mkdir -p "$FRAMED/en-US"
for d in iphone:iphone-6.9 ipad:ipad-13 mac:mac duo:iphone-duo; do
  [ -n "$(ls "$out/${d%%:*}" 2>/dev/null)" ] && mv "$out/${d%%:*}" "$FRAMED/en-US/${d#*:}"
done
