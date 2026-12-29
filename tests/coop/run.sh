#!/bin/bash
# builds the simulator and plays every mode on a clean, a home and a bad connection
cd "$(dirname "$0")/../.." || exit 1
gcc -O2 -w -Itests/coop/shim -Isource -o tests/coop/coop tests/coop/main.c tests/coop/shim/stubs.c source/world.c source/lua/*.c -lm || exit 1
[ -e romfs: ] || ln -s romfs romfs:
rc=0; pids=()
for a in "0 1 0 0" "1 1 0 0" "2 3 2 1" "3 3 2 1" "0 6 4 5" "1 9 6 10" "1 6 4 5 2" "3 9 6 10 2"; do
  tests/coop/coop tests/coop/play.lua $a > "/tmp/coop_${a// /_}.log" 2>&1 & pids+=("$!:$a")
done
for p in "${pids[@]}"; do a=${p#*:}; wait ${p%%:*} && echo "pass  $a" || { echo "FAIL  $a"; grep -v "  ok" "/tmp/coop_${a// /_}.log" | head -8; rc=1; }; done
rm -f romfs:; exit $rc
