#!/bin/bash
echo "== $2"; grep -E "error:|BUILD " "$RUNNER_TEMP/b.log" | sort -u | cut -c1-240 | head -12
grep -E "actool" "$RUNNER_TEMP/b.log" | grep -oE "[^ /]+\.icon |--app-icon [^ ]+" | sort | uniq -c
app="$(find "$1/Build/Products" -maxdepth 2 -name '*.app' | grep -v Helper | head -1)"; echo "APP $app"
find "$app" \( -name 'Assets.car' -o -name '*.icns' -o -name 'AppIcon*.png' -o -name 'Blip*.png' \) | head -40 | sed "s#$app##"
for p in "$app/Contents/Info.plist" "$app/Info.plist"; do [ -f "$p" ] && plutil -p "$p" | grep -A10 -iE "bundleicon|alternate" | head -60; done
car="$(find "$app" -name Assets.car | head -1)"; [ -n "$car" ] && xcrun assetutil --info "$car" | grep -E '"(Name|AssetType)" : ".*([Ii]con|Blip).*"' | sort | uniq -c | head -30
if [ -d "$app/Contents" ]; then
  ic="$(ls "$app"/Contents/Resources/*.icns 2>/dev/null | head -1)"; [ -n "$ic" ] && python3 -c "
import struct,sys
d=open(sys.argv[1],'rb').read();o=8;k=[]
while o<len(d)-8:
    n=struct.unpack('>I',d[o+4:o+8])[0];k.append(d[o:o+4].decode('latin1'));o+=max(n,8)
print('icns sizes',k)" "$ic"
  swift "$GITHUB_WORKSPACE/.tmpci/finder.swift" "$app" "$RUNNER_TEMP/f.png" && magick "$RUNNER_TEMP/f.png" -resize 320x320 -background '#d8d8d8' -flatten -quality 85 "$RUNNER_TEMP/f.jpg" && echo "IMG-BEGIN finder-$2" && base64 -i "$RUNNER_TEMP/f.jpg" | fold -w 4000 && echo IMG-END
fi
exit 0
