#!/bin/sh
# One-time: fetch Apple Root CA G3 into Sources/MillerSuite/Resources and refuse it unless the SHA-256 matches.
# Expected fingerprint is Apple's published value for AppleRootCA-G3; re-check it against
# https://www.apple.com/certificateauthority/ before trusting this script.
set -eu
EXPECT="63343ABFB89A6A03EBB57E9B3F5FA7BE7C4F5C756F3017B3A8C488C3653E9179"
OUT="$(dirname "$0")/../Sources/MillerSuite/Resources/AppleRootCA-G3.cer"
mkdir -p "$(dirname "$OUT")"
curl -fsSL https://www.apple.com/certificateauthority/AppleRootCA-G3.cer -o "$OUT.tmp"
GOT=$(openssl x509 -inform DER -in "$OUT.tmp" -noout -fingerprint -sha256 | sed 's/.*=//; s/://g' | tr a-f A-F)
[ "$GOT" = "$EXPECT" ] || { rm -f "$OUT.tmp"; echo "fingerprint mismatch: $GOT" >&2; exit 1; }
mv "$OUT.tmp" "$OUT"; echo "ok $OUT"
