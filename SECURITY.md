# Security

Monkr runs entirely in your browser, and we want it to stay a place where your screenshots never leave your computer.

## How to report a problem

Please report it privately, so it can be fixed before anyone can misuse it:

1. Open this repository's **Security** tab.
2. Choose **Report a vulnerability**.
3. Tell us what you found, how to reproduce it, and which version or commit you tested.

Please do not open a public issue or share details elsewhere until a fix is out. Please leave real
personal data, passwords and keys out of the report; made-up examples are plenty.

## What to expect

- A reply within a few days.
- A fix as quickly as we can make a safe one.
- Credit in the release notes, unless you would rather stay unnamed.

## What is in scope

- **Opening files:** `.monkr` project files, imported images and shared links. Look for script injection, crashes and anything that makes a file run code.
- **Privacy:** anything that uploads your images or sends them anywhere. Monkr should do none of that.
- **The command-line renderer** (`monkr render`): bad input handling, and writing outside where it was told to.
- **The offline cache and the page itself:** cross-site scripting and anything that lets another site take over the app.

## What is not in scope

- Someone who already has full control of your computer or browser.
- Device frames that look slightly off; those are welcome as ordinary issues.

## Supported versions

Only the latest release gets security fixes. Please update before reporting, if you can.

Thank you for helping keep your work private.
