#!/bin/sh
set -eu
test "$(dpkg --print-architecture)" = armhf
export DEBIAN_FRONTEND=noninteractive
sed -i 's|http://snapshot.debian.org|https://snapshot.debian.org|g' /etc/apt/sources.list.d/debian.sources
apt-get -o Acquire::Retries=3 -o Acquire::https::Timeout=70 update
if [ -f /tmp/gcc-m3.deb ]; then
    expected=$(apt-cache show g++-12 | awk '$1=="SHA256:" && !seen++ {print $2}')
    test -n "$expected"
    printf '%s  %s\n' "$expected" /tmp/gcc-m3.deb | sha256sum -c
    mv /tmp/gcc-m3.deb '/var/cache/apt/archives/g++-12_12.2.0-14+deb12u1_armhf.deb'
fi
apt-get -o Dpkg::Use-Pty=0 -o Acquire::Retries=3 -o Acquire::https::Timeout=70 -y --no-install-recommends install \
    g++ make libc6-dev autoconf automake libtool pkg-config meson ninja-build \
    libwayland-dev wayland-protocols libpixman-1-dev libxkbcommon-dev libinput-dev \
    libdrm-dev libgbm-dev libegl-dev libgles-dev libxml2-dev libglib2.0-dev libudev-dev libseat-dev hwdata
test ! -d /usr/include/android
ln -s /src/android-headers /usr/include/android

cd /src/libhybris/hybris
export CPPFLAGS=-I/src/wayland-private/egl
./autogen.sh
./configure --prefix=/opt/hybris --enable-arch=arm --enable-mali-quirks --enable-wayland \
    --with-android-headers=/src/android-headers --with-default-egl-platform=x11 \
    --with-default-hybris-ld-library-path=/vendor/lib/egl:/vendor/lib/hw:/vendor/lib:/system/lib
make -j2
make install
unset CPPFLAGS
readelf -hA /opt/hybris/lib/libEGL.so > /artifacts/libhybris-elf.txt

cd /src/wlroots
multiarch=$(gcc -dumpmachine)
export PKG_CONFIG_PATH=/opt/hybris/lib/pkgconfig
export LIBRARY_PATH=/opt/hybris/lib
export LD_LIBRARY_PATH=/opt/hybris/lib
meson setup build --prefix=/opt/wlr --libdir="lib/$multiarch" -Dexamples=false -Dxwayland=disabled -Dx11-backend=disabled
ninja -j2 -C build install

cd /src/cage
export PKG_CONFIG_PATH="/opt/wlr/lib/$multiarch/pkgconfig:$PKG_CONFIG_PATH"
export LD_LIBRARY_PATH="/opt/wlr/lib/$multiarch:$LD_LIBRARY_PATH"
meson setup build --prefix=/opt/wlr -Dxwayland=false -Dman-pages=disabled
ninja -j2 -C build install

readelf -hA /opt/wlr/bin/cage > /artifacts/cage-elf.txt
readelf -dW /opt/wlr/bin/cage "/opt/wlr/lib/$multiarch/libwlroots.so" > /artifacts/graphics-needed.txt
ldd /opt/wlr/bin/cage | tee /artifacts/cage-ldd.txt
if grep -q 'not found' /artifacts/cage-ldd.txt; then
    exit 1
fi
/opt/wlr/bin/cage -v
mkdir -p /opt/third-party-notices
mkdir -p /opt/third-party-notices/libhybris
cp /src/libhybris/LICENSE.* /opt/third-party-notices/libhybris/
cp /src/wlroots/LICENSE /opt/third-party-notices/wlroots.txt
cp /src/cage/LICENSE /opt/third-party-notices/cage.txt
cp /src/wayland-private/COPYING /opt/third-party-notices/wayland.txt
tar -C /opt -cf /artifacts/graphics-armhf.tar hybris wlr third-party-notices
