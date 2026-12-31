# Come and help

Thanks for looking under the hood of Monkr. It makes device mockups in your browser, and has a command-line renderer for the same thing. Bug reports, ideas, small fixes and good questions are all welcome, and you don't need to be an expert.

## Before you start

- Please read our [Code of Conduct](CODE_OF_CONDUCT.md). Be kind; assume good intent.
- For anything bigger than a small fix, please **open an issue first** so we can talk about the approach
  before you spend a week on it.
- Found a security problem? Do not open a public issue. Follow [SECURITY.md](SECURITY.md) instead.

## Build and test

You need Node.js and npm.

```sh
npm install
npm run dev        # http://localhost:5173
npm test           # unit and headless end-to-end tests
npm run check      # svelte-check must report no errors
npm run build
```

The end-to-end tests drive a real Chromium (`npx playwright install chromium` once) and skip themselves if there is no browser. CI runs the tests and the check on every pull request.

## Style

Monkr is a Svelte and TypeScript project. Follow the code around your change, and keep `svelte-check` clean. Nothing the user opens should be uploaded anywhere.

## Proposing a change

1. Fork the repository and make a branch.
2. Keep the change focused: one idea per pull request, with the tests that go with it.
3. Run the checks above, then open a pull request that says what changed and why.

## License of your contribution

Contributions are accepted under the project's [GNU AGPL-3.0-or-later license](LICENSE). By opening a pull request you confirm that you wrote the change, or have the right to submit it, and that it may be distributed under that license.

Outside contributions also need the [contributor agreement](CLA.md). Tick its box in your pull request. If any part comes from someone else, say so, and say under which license. The name, icon and artwork are not licensed: see [TRADEMARKS.md](TRADEMARKS.md).

## Reporting a bug

Open an issue and tell us what you did, what you expected, what happened instead, and your version and
device or system. A screenshot or log helps. Please leave personal data out of it.

Thanks again. We are glad you are here.
