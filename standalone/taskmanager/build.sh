#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")/src-tree"
packages=(gtk+-3.0 libwnck-3.0 libxfce4ui-2 libxfce4util-1.0 libxfconf-0 cairo-gobject x11 xmu gio-unix-2.0)
pkg-config --exists "${packages[@]}"
glib-compile-resources --sourcedir=src --generate-source --target=src/task-manager-resources.c src/task-manager.gresource.xml
mkdir -p ../build
read -r -a cflags <<< "$(pkg-config --cflags "${packages[@]}")"
read -r -a libs <<< "$(pkg-config --libs "${packages[@]}")"
gcc -O2 -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -DHAVE_CONFIG_H -I. "${cflags[@]}" src/*.c -o ../build/xfce4-taskmanager "${libs[@]}" -lm 2>../build/build.log
printf 'Built %s\n' "$PWD/../build/xfce4-taskmanager"
