#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $EUID != 0 ]] || { echo "Run tests as your normal user." >&2; exit 1; }
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
bash install.sh --check
out="$PWD/out"
for test in Checks MonitorTests IconChecks ActionTests; do
    swiftc Sources/Driver.swift Sources/PortIcon.swift Sources/Monitor.swift out/BuildIdentity.swift "Tests/$test.swift" -o "$out/$test"
    if [[ $test == IconChecks ]]; then (cd "$out" && ./IconChecks); else "$out/$test"; fi
done
cd Driver
for test in tests/test_*.c; do
    binary="$out/$(basename "$test" .c)"
    clang -O1 -g -Wall -Wextra -fsanitize=address,undefined "$test" -framework IOKit -framework CoreFoundation -framework SystemConfiguration -lpthread -o "$binary"
    "$binary"
done
echo 'Tests passed. No driver installed or unloaded.'
