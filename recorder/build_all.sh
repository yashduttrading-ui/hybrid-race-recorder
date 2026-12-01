#!/bin/bash
# Build one .prg per supported watch into bin/devices/ and list any that fail.
# Usage: ./build_all.sh [device ...]     (no arguments = every product in manifest.xml)
# Needs the Connect IQ SDK (SDK_DIR) and your developer key (KEY).
set -u
cd "$(dirname "$0")"
SDK_DIR="${SDK_DIR:-../.sdk}"
KEY="${KEY:-$HOME/.config/garmin-hub/developer_key.der}"
export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17}"
mkdir -p bin/devices
if [ $# -gt 0 ]; then
  DEVICES="$*"
else
  DEVICES=$(grep -o 'iq:product id="[^"]*"' manifest.xml | sed 's/.*id="//; s/"//')
fi
ok=0; bad=0; : > bin/devices/failed.txt
for d in $DEVICES; do
  if out=$("$SDK_DIR/bin/monkeyc" -d "$d" -f monkey.jungle -o "bin/devices/$d.prg" -y "$KEY" 2>&1); then
    ok=$((ok + 1))
  else
    bad=$((bad + 1))
    echo "== $d" >> bin/devices/failed.txt
    echo "$out" | grep -E "ERROR" | head -5 >> bin/devices/failed.txt
  fi
done
echo "built $ok, failed $bad"
[ "$bad" -eq 0 ] || cat bin/devices/failed.txt
