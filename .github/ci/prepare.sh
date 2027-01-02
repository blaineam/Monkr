#!/usr/bin/env bash
# The web app's packages. The Apple app needs nothing beforehand.
set -euo pipefail
[ "$(uname)" = Darwin ] || npm ci --no-audit --no-fund
