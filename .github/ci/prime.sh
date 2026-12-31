#!/bin/bash
# usage: prime.sh <one purchase test> <xcodebuild arguments>
# On a simulator or Mac that has never run a StoreKit test, the first test process can stall for good at Product.purchase();
# the next one buys normally. This spends that first process on one purchase test, in its own build folder, and ignores how
# it ends. The same test runs again, and counts, with the rest.
set -uo pipefail
only=$1; shift
xcodebuild test "$@" -only-testing:"$only" -derivedDataPath "${RUNNER_TEMP:?}/dd-prime" -parallel-testing-enabled NO -skipPackagePluginValidation -skipMacroValidation \
  -test-timeouts-enabled YES -maximum-test-execution-time-allowance 120 -default-test-execution-time-allowance 120 > "$RUNNER_TEMP/prime.log" 2>&1
echo "priming run ended with $?"
grep -E "Test [Cc]ase .*(passed|failed)|✔ Test|✘ Test|\*\* " "$RUNNER_TEMP/prime.log" | tail -5
exit 0
