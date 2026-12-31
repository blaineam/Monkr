#!/usr/bin/env python3
"""CI only: one made-up app in the family the registry leaves empty, and a plain square for every listed app's icon,
so the bundle checks see two families and every picture without the private list or icons."""
import json, os, struct, sys, zlib
registry, icons = sys.argv[1], sys.argv[2]
plans = json.load(open(registry))
for family, made_up in (("games", "com.example.game"), ("utilities", "com.example.utility")):
    if not plans.get(family):
        plans[family] = [made_up]
json.dump(plans, open(registry, "w"))
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 64, 64, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress((b"\0" + bytes((90, 90, 200)) * 64) * 64)) + chunk(b"IEND", b""))
os.makedirs(icons, exist_ok=True)
info = {"info": {"author": "xcode", "version": 1}}
json.dump(info, open(os.path.join(icons, "Contents.json"), "w"))
for app in plans["games"] + plans["utilities"]:
    folder = os.path.join(icons, "SuiteIcon-" + app + ".imageset")
    if not os.path.isdir(folder):
        os.makedirs(folder)
        open(os.path.join(folder, "icon.png"), "wb").write(png)
        json.dump(dict(info, images=[{"idiom": "universal", "filename": "icon.png"}]), open(os.path.join(folder, "Contents.json"), "w"))
