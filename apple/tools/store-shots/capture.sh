#!/usr/bin/env bash
# The raw captures frame.mjs frames, drawn by StoreShotsTests from a sample screenshot (nothing of anybody's own).
#
#   apple/tools/store-shots/capture.sh iphone|ipad|mac
#
# Writes store-shots/flat/<device>-<scene>.png (the iPhone run also draws the Duo's two panels) and the same pictures as
# store-shots/<device>/NN-<scene>.png for the checks in blaineam/ark (screenshots/ci).
set -euo pipefail
cd "$(dirname "$0")/../../.."; root="$PWD"
leg="${1:?iphone, ipad or mac}"; flat="$root/store-shots/flat"; mkdir -p "$flat"
log="${SHOTS_LOG:-${TMPDIR:-/tmp}/monkr-shots.log}"; dd="${TMPDIR:-/tmp}/monkr-shots"
key=mac; dest=platform=macOS; sign=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS=)
if [ "$leg" != mac ]; then
  name="iPhone 17 Pro Max"; key=iphone-6.9; [ "$leg" = ipad ] && { name="iPad Pro 13-inch (M5)"; key=ipad-13; }
  dest="id=$(xcrun simctl list devices available -j | python3 -I -c 'import json,sys
d = json.load(sys.stdin)["devices"]
v = lambda r: [int(n) for n in r.rsplit("iOS-", 1)[-1].split("-")]
print([x["udid"] for r in sorted((r for r in d if "iOS-" in r), key=v) for x in d[r] if x["name"] == sys.argv[1]][-1])' "$name")"
  sign=(CODE_SIGNING_ALLOWED=NO)
fi
(cd apple && xcodegen generate >/dev/null &&
  TEST_RUNNER_MONKR_SNAP_DIR="$flat" xcodebuild test -project Monkr.xcodeproj -scheme Monkr -destination "$dest" -derivedDataPath "$dd" \
    -only-testing:MonkrAppTests/StoreShotsTests "${sign[@]}" >>"$log" 2>&1) || { grep -E "error:|failed" "$log" | tail -20; exit 1; }
mkdir -p "store-shots/$key"; n=0
for s in hero tilt light export; do
  n=$((n + 1)); [ -f "$flat/$leg-$s.png" ] || continue
  cp "$flat/$leg-$s.png" "store-shots/$key/$(printf '%02d' $n)-$s.png"
done
