#!/bin/bash
# Build the test version for one or more watches and run every unit test in the Connect IQ simulator.
# Usage: ./test_device.sh marqathlete fr265 venu3 instinct2
set -u
cd "$(dirname "$0")"
SDK_DIR="${SDK_DIR:-../.sdk}"
KEY="${KEY:-$HOME/.config/garmin-hub/developer_key.der}"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17}"
mkdir -p bin/test

if ! pgrep -f "ConnectIQ.app/Contents/MacOS/simulator" > /dev/null; then
  "$SDK_DIR/bin/connectiq" > /dev/null 2>&1 &
  for i in $(seq 1 30); do
    pgrep -f "ConnectIQ.app/Contents/MacOS/simulator" > /dev/null && break
    sleep 1
  done
  sleep 3
fi

status=0
for d in "$@"; do
  echo "=== $d"
  if ! "$SDK_DIR/bin/monkeyc" -d "$d" -f monkey.jungle -o "bin/test/$d.prg" -y "$KEY" --unit-test > "bin/test/$d.build.log" 2>&1; then
    grep ERROR "bin/test/$d.build.log" | head -5
    status=1
    continue
  fi
  "$SDK_DIR/bin/monkeydo" "bin/test/$d.prg" "$d" -t > "bin/test/$d.log" 2>&1
  grep -E "DEBUG|does not fit|FAIL|ERROR|Exception|PASSED|FAILED" "bin/test/$d.log" | grep -v "^PASS$"
  grep -q "^PASSED" "bin/test/$d.log" || status=1
done
exit $status
