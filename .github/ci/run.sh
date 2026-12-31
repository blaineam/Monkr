#!/bin/bash
# usage: run.sh <name> <xcodebuild action and arguments>
set -uo pipefail
name=$1; shift
out="${RUNNER_TEMP:?}/out"; mkdir -p "$out"
xcodebuild "$@" -resultBundlePath "$out/$name.xcresult" -parallel-testing-enabled NO -skipPackagePluginValidation -skipMacroValidation \
  -test-timeouts-enabled YES -maximum-test-execution-time-allowance 600 > "$out/$name.log" 2>&1
status=$?
grep -E "Test [Cc]ase .*(passed|failed|skipped)|✘|✔ Test run|✘ Test run|Executed [0-9]+|error:|\*\* " "$out/$name.log" | tail -150
sed -n '/^Failing tests:/,/^\*\* TEST/p' "$out/$name.log" | head -40
exit $status
