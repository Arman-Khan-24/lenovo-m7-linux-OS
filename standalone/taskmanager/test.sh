#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
read -r -a cflags <<< "$(pkg-config --cflags gtk+-3.0 libwnck-3.0 libxfconf-0 libxfce4ui-2 cairo-gobject)"
read -r -a libs <<< "$(pkg-config --libs gtk+-3.0 libwnck-3.0 libxfconf-0 libxfce4ui-2 cairo-gobject)"
gcc -O1 -g -Wno-deprecated-declarations -fsanitize=address,undefined -ffunction-sections -fdata-sections -DHAVE_CONFIG_H -Isrc-tree "${cflags[@]}" tests/grouping.c src-tree/src/app-manager.c -Wl,--gc-sections -o build/test-grouping "${libs[@]}"
# LeakSanitizer cannot inspect threads under this execution sandbox's tracing.
ASAN_OPTIONS=detect_leaks=0 build/test-grouping
