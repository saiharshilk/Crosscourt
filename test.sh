#!/bin/bash
set -eu
cd "$(dirname "$0")"
bin="$(mktemp -d)"
trap 'rm -f "$bin/test"; rmdir "$bin"' EXIT
swiftc -O Physics.swift Motion.swift Footwork.swift Match.swift Tests/main.swift -o "$bin/test"
"$bin/test"
../Crosscourt.app/Contents/MacOS/Crosscourt --keys
