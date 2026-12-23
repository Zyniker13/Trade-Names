#!/bin/sh
# Every check that does not need a Mac. CI runs this script on Linux.
set -eu
cd "$(dirname "$0")/.."

sh scripts/check-licensed-data.sh
(cd Packages/ColorBook && sh Tools/checksums.sh && python3 Tools/build-ridgway.py --check)
python3 Tools/build-words.py --check
swift format lint --strict --recursive Sources Tests App Package.swift
swift build --build-tests -Xswiftc -warnings-as-errors
swift test --skip-build
(cd Packages/ColorBook && swift test -Xswiftc -warnings-as-errors)
