<p align="center">
  <a href="https://wemiller.com/tools/monkr/"><img src="docs/readme/icon.png" width="128" height="128" alt="Monkr's icon"></a>
</p>

<h1 align="center">Monkr</h1>

<p align="center"><b>Dress up your screenshots.</b></p>

<p align="center">
  <a href="https://wemiller.com/tools/monkr/app/"><img src="docs/readme/open.png" height="44" alt="Open Monkr in your browser"></a>&nbsp;
  <a href="https://wemiller.com/tools/monkr/"><img src="docs/readme/website.png" height="44" alt="See more on the website"></a>
</p>

<p align="center">
  <img src="docs/readme/hero.webp" width="100%" alt="The Monkr editor with a tilted phone on a pink and blue background, next to two app screenshots in iPhone frames">
</p>

You made something, and you want to show it off. A bare screenshot looks like evidence. The same screenshot in a tilted phone, on a nice background, looks like a launch.

Monkr does that in your browser. Drop in a screenshot, pick a device and a background, and download the picture. There's no account, no watermark, and your images never leave your computer.

## What's in the wardrobe

- **Real device frames.** iPhones, iPads, Macs, Apple Watch, Apple TV, a few Android phones and plain browser windows. Move, scale, rotate and tilt them in 3D.
- **Store pictures at the right size.** There's a canvas for the App Store and Google Play sizes, and one background can run across a whole set.
- **Backgrounds and words.** Gradients, photos, your own pictures or nothing at all, plus headlines in the font you like.
- **Mockups that move.** Seven animations, from a full spin to a gentle float, saved as video.
- **Projects that wait for you.** Your work saves itself in the browser. Export a `.monkr` file to keep it safe or move it to another computer.
- **A command line.** Frame a whole folder of screenshots without a single click. The result matches the Export button pixel for pixel.

[Everything Monkr can do](docs/FEATURES.md) has the full list of devices, sizes and settings.

## Get it

[Open Monkr](https://wemiller.com/tools/monkr/app/) and start dressing. It's free, and there's nothing to install.

## Run your own

You need Node.js and npm.

```sh
git clone https://github.com/blaineam/Monkr.git
cd Monkr
npm install
npm run dev
```

Then open http://localhost:5173. To host it yourself, run `npm run build` and put the `build` folder on any web server.

- [How Monkr works](docs/HOW-IT-WORKS.md): self-hosting, the parts it's made of, and where to find things in the code.
- [Monkr from the command line](docs/COMMAND-LINE.md): framing pictures and making videos in bulk, with music from [Tom](https://github.com/blaineam/Tom) if you want it.
- [Apple's official frames](docs/APPLE-BEZELS.md): how they get in here and stay up to date.

## Lend a paw

Bugs, ideas and pull requests are all welcome. [Open an issue](https://github.com/blaineam/Monkr/issues), or read [how to contribute](CONTRIBUTING.md) first. We keep things friendly here, and the [code of conduct](CODE_OF_CONDUCT.md) says how. For a security problem, please use **Report a vulnerability** on the Security tab.

## License

Monkr's code is free software under the [GNU AGPL, version 3 or later](LICENSE). Read it, learn from it, change it and share it, as long as you pass the same freedoms on.

The name, icon and artwork stay with Monkr, and [TRADEMARKS.md](TRADEMARKS.md) explains what that means for a fork. Apple's device frames stay Apple's, under [Apple's own terms](docs/APPLE-BEZELS.md#license).

<p align="center"><sub>Made by <a href="https://wemiller.com">Blaine Miller</a>, along with <a href="https://wemiller.com/apps/">a whole family of apps</a>.</sub></p>
