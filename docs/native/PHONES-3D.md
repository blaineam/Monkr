# 3D phones (native app)

A device can be drawn as a real 3D phone instead of a flat frame: turn it to any angle, front or back, in pictures and
video. Status: planned for Monkr 1.1, after 1.0 clears App Review. Not in any store build yet.

## Where it lives, and why native

- Paid extras exist only in the Mac and iPhone app (`ExportPolicy`, `Entitlements`, StoreKit). The web app is free and
  has nothing to unlock, so a paid 3D phone has to be native. The web keeps its free body-depth look.
- `.monkr` files gain one optional key per device, `model3d` (`enabled`, `body`, `reflections`). The web editor and
  older app builds ignore it and show the flat frame, posed the same way.

## The models are ours

`tools/phones3d` makes every model in code (`node tools/phones3d/build.mjs`, checked for drift by `npm test`):

- size and thickness from the maker's public spec page;
- the front from measurements of the frame art already in Monkr;
- where the buttons, Camera Control, cameras and flash sit: measured from the small pictures in Apple's public iPhone User
  Guide (the "iPhone 18 Pro" page and its neighbours), front and back pictures compared. Camera Control sits at a
  different height on each size, so it is set per model;
- Camera Control is glass tinted like the band, as Apple's product pictures show it (iPhone 18 Pro, 17 and Air pages);
- shapes, depths and materials on the camera side by eye;
- no bought or downloaded mesh, no logo, and nothing taken from Apple's accessory drawings (their terms grant no rights).

Two bodies: **This Phone** (iPhone 18 Pro and Pro Max, 17 Pro and Pro Max, 17, Air) and **Neutral**, the same
proportions with no buttons, cameras, cut-out or ports, for every phone except the folding one.

## What the makers' rules say (read 22 December 2026)

Owning the mesh settles copyright, not the look of the product it shows. Apple's
[marketing guidelines](https://developer.apple.com/app-store/marketing/guidelines/) list "Rendering in 3D or creating any
simulation of an Apple product" as an unauthorized use, and ask that generic devices leave out details unique to Apple.
That is why the Neutral body exists and why the inspector says so next to This Phone. The owner chose on 22 December 2026
to ship both, knowing Apple may object. Removing a detailed phone is one line in `tools/phones3d/specs.mjs` per phone (`back`) and a rebuild.

## How it is drawn

`PhoneRenderer` (Metal) draws the phone with the same 1200 px lens, tilt order and placement as the flat frame, then
Core Image adds the shadow and glow as for any device. Tests check that it lands on the flat frame and that the
screenshot's colours come through unchanged. The materials and lights are in `phone-studio.txt`, written in the part of
the language that GLSL and Metal share, so the look can be previewed without a Mac. With no GPU the flat frame is used
and a warning is noted.

## Free and paid

Trying a 3D phone in the editor is free; exporting one needs `ProFeature.device3D`, unlocked by the same upgrade as the
other extras.
