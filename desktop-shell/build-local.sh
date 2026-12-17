#!/bin/sh
set -eu
if [ "$#" -ne 1 ]; then
    echo "Usage: $0 NEW_BUILD_DIRECTORY" >&2
    exit 2
fi
source_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
mkdir -- "$1"
cd -- "$1"
moc=$(qmake -query QT_HOST_BINS)/moc
"$moc" "$source_dir/launcher.cpp" -o launcher.moc
c++ -std=c++17 -O2 -fPIC -I. "$source_dir/launcher.cpp" -o m7-shell \
    $(pkg-config --cflags --libs Qt5Quick)
