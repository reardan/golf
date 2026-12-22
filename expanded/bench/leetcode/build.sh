#!/bin/bash
# build.sh — compile every Golf and C++ solution into bin/ (gitignored)
set -e
B=$(cd "$(dirname "$0")" && pwd); G=$(cd "$B/../.." && pwd)
mkdir -p "$B/bin"
for f in "$B"/golf/*.golfj; do n=$(basename "$f" .golfj); (cd "$G" && tools/golfc -j "$f" "$B/bin/$n"); done
# W20: a fast form (golf/fast/NAME.golfj, kept where the shortest solution
# uses a slower algorithm) is bin/NAME_fast.
for f in "$B"/golf/fast/*.golfj; do [ -f "$f" ] || continue; n=$(basename "$f" .golfj); (cd "$G" && tools/golfc -j "$f" "$B/bin/${n}_fast"); done
for f in "$B"/cpp/*.cpp; do n=$(basename "$f" .cpp); g++ -O2 -std=c++17 -o "$B/bin/${n}_cpp" "$f"; done
