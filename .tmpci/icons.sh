#!/bin/bash
# throwaway check: what the system makes of each .icon file
set -u
out="$RUNNER_TEMP/r"; mkdir -p "$out"
xd="$(xcode-select -p)/.."; tool="$(find "$xd" /Applications -path '*Icon Composer.app*' -name ictool -type f 2>/dev/null | head -1)"
xcodebuild -version | tr '\n' ' '; echo "ictool=$tool"; "$tool" --help 2>&1 | head -30
show() { magick "$1" -background '#d8d8d8' -flatten -quality 82 "$1.jpg"; echo "IMG-BEGIN $2"; base64 -i "$1.jpg" | fold -w 4000; echo "IMG-END"; }
git ls-files | grep -E '\.icon/icon\.json$' | sed 's#/icon\.json##' | grep -v ' 2\.icon' | while read -r ic; do
  n="$(basename "$ic" .icon)"; w="$out/$n"; mkdir -p "$w"
  for p in macOS iOS; do for a in Default Dark TintedLight ClearLight; do
    "$tool" "$ic" --export-image --output-file "$w/$p-$a.png" --platform $p --rendition $a --width 256 --height 256 --scale 1 > "$w/log" 2>&1; [ -s "$w/$p-$a.png" ] || "$tool" "$ic" --export-preview $p $a 256 256 1 "$w/$p-$a.png" > "$w/log" 2>&1; [ -s "$w/$p-$a.png" ] || { echo "ictool $n $p $a: $(head -3 "$w/log")"; }
  done; done
  rm -rf "$w/car"; mkdir -p "$w/car"
  xcrun actool "$ic" --compile "$w/car" --platform macosx --minimum-deployment-target 14.0 --app-icon "$n" --output-partial-info-plist "$w/p.plist" --errors --warnings --notices 2>&1 | grep -iE "error|warning|\.icns|\.car" | head
  mkdir -p "$w/ios"; xcrun actool "$ic" --compile "$w/ios" --platform iphoneos --target-device iphone --target-device ipad --minimum-deployment-target 17.0 --app-icon "$n" --output-partial-info-plist "$w/pi.plist" --errors --warnings 2>&1 | grep -iE "error|warning|\.png" | head
  [ -f "$w/car/$n.icns" ] && sips -s format png -Z 256 "$w/car/$n.icns" --out "$w/old-mac.png" >/dev/null 2>&1
  o="$(ls "$w"/ios/*60x60@2x.png 2>/dev/null | head -1)"; [ -n "$o" ] && sips -Z 256 "$o" --out "$w/old-ios.png" >/dev/null
  magick montage "$w"/macOS-Default.png "$w"/macOS-Dark.png "$w"/macOS-TintedLight.png "$w"/macOS-ClearLight.png "$w"/old-mac.png "$w"/iOS-Default.png "$w"/iOS-Dark.png "$w"/iOS-TintedLight.png "$w"/iOS-ClearLight.png "$w"/old-ios.png -tile 5x -geometry 256x256+6+6 -background '#d8d8d8' "$w/sheet.png" 2>&1 | head -3
  [ -f "$w/sheet.png" ] && show "$w/sheet.png" "$n"
done
exit 0
