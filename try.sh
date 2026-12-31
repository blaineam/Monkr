#!/usr/bin/env bash
# Builds what is in this folder and puts it on your connected devices and this Mac: ./try.sh, or ./try.sh ios, ./try.sh --list.
# Only for trying a change quickly. It never archives, uploads, tags or releases; a tag does that, on GitHub.
set -euo pipefail
cd "$(dirname "$0")"
ark="${ARK:-../ark}"
if [ ! -f "$ark/release/apple/try.mjs" ]; then
  ark="$HOME/Library/Caches/ark"
  if [ -d "$ark/.git" ]; then git -C "$ark" pull -q --ff-only || true; else git clone -q --depth 1 https://github.com/blaineam/ark "$ark"; fi
fi
exec node "$ark/release/apple/try.mjs" "$@"
