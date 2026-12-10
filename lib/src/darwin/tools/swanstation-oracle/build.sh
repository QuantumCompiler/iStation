#!/bin/sh
# SPDX-License-Identifier: MIT
# SPDX-FileCopyrightText: 2026 iStation contributors
#
# Builds the oracle: SwanStation's libretro core, cloned at the pinned commit and built unmodified
# into .build/ (no one opens .build/swanstation or .build/build: its source is never read),
# libretro.h from libretro-common (MIT) at its own pin, and frontend.c; then calibrates where VRAM sits
# in that core's serialized state (.build/vram-calibration, naming the core). The core's build output goes
# to .build/swanstation-build.log, never to the terminal: compiler messages can quote its source, so
# a session that writes core code never opens that log. Needs Xcode's command-line tools, git, curl,
# CMake and Ninja (brew install cmake ninja).
set -eu
cd "$(dirname "$0")"
SWANSTATION=631f0fb31b809e0f889d7c551fe695788e39c1d3
LIBRETRO_COMMON=d9597c359a5ca8399a4e244f816e7e975a92a2aa

for tool in git curl cc cmake ninja; do
    command -v "$tool" >/dev/null || { echo "$tool is missing: see README.md." >&2; exit 1; }
done

mkdir -p .build/include
[ -d .build/swanstation ] || git clone -q https://github.com/libretro/swanstation .build/swanstation
# A clone from before the pin moved has to fetch it first.
git -C .build/swanstation cat-file -e "$SWANSTATION^{commit}" 2>/dev/null || git -C .build/swanstation fetch -q origin
git -C .build/swanstation checkout -q --force "$SWANSTATION"
# CMake by .build's physical path: .build can be a link into another checkout's, and CMake refuses a
# build tree configured from another source path. A tree configured from another one (a link's, before
# this rule) is built afresh; .build/build.source names the path the tree was configured from.
BUILD=$(cd -P .build && pwd)
if [ "$(cat .build/build.source 2>/dev/null)" != "$BUILD/swanstation" ]; then
    rm -rf .build/build
    echo "$BUILD/swanstation" >.build/build.source
fi
if ! { cmake -S "$BUILD/swanstation" -B "$BUILD/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 &&
       cmake --build "$BUILD/build" --target swanstation_libretro; } >.build/swanstation-build.log 2>&1; then
    echo "SwanStation's build failed; its output is in .build/swanstation-build.log." >&2
    exit 1
fi

# libretro.h once per pin: the stamp names the commit the header came from.
if [ "$(cat .build/include/libretro.h.pin 2>/dev/null)" != "$LIBRETRO_COMMON" ]; then
    curl -fsSL "https://raw.githubusercontent.com/libretro/libretro-common/$LIBRETRO_COMMON/include/libretro.h" -o .build/include/libretro.h ||
        { echo "libretro.h couldn't be fetched from libretro-common." >&2; exit 1; }
    echo "$LIBRETRO_COMMON" >.build/include/libretro.h.pin
fi
cc -std=c11 -O2 -Wall -Wextra -Wno-unused-parameter -I.build/include frontend.c -o .build/oracle

# VRAM's place in the core's serialized state, found afresh on every build: a run of a program built in
# code that draws a known pattern. A run refuses to start without it, so a failed calibration leaves none;
# it names the core it was made with (by its physical path), and a run with any other core refuses too.
# Its output (the options asked and answered, the result) goes to .build/vram-calibration.log.
rm -f .build/vram-calibration
if ! .build/oracle .build/build/swanstation_libretro.dylib --calibrate .build/vram-calibration 2>.build/vram-calibration.log; then
    echo "The VRAM calibration failed: a changed pin or GPU option may have moved VRAM. From .build/vram-calibration.log:" >&2
    tail -n 2 .build/vram-calibration.log >&2
    exit 1
fi
grep '^\[calibration\] VRAM' .build/vram-calibration.log
echo "Built: .build/oracle .build/build/swanstation_libretro.dylib --bios <image> [--exe <file>] [--frames <n>] [--frame-trace <trace>] [--log <file>] [--ram-dump <file>] [--vram-dump <file>]"
