#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
archive=Vendor/libjpeg-turbo-3.2.1.tar.gz
expected=c27ad72a68da151177929aa969ae773a2da5ac2af9ce946079314fdac8cece7f
actual=$(shasum -a 256 "$archive" | cut -d ' ' -f 1)
if [[ "$actual" != "$expected" ]]; then echo "JPEG source checksum mismatch" >&2; exit 1; fi
if [[ ! -d Vendor/libjpeg-turbo-3.2.1 ]]; then tar -xzf "$archive" -C Vendor; fi
if [[ -f .build/jpeg-install/lib/libjpeg.a ]]; then exit 0; fi
cmake_bin="${POST_CMAKE:-cmake}"
if ! command -v "$cmake_bin" >/dev/null 2>&1; then
  echo "CMake 3.15+ is required. Set POST_CMAKE=/absolute/path/to/cmake. No automatic downloads." >&2
  exit 1
fi
"$cmake_bin" -S Vendor/libjpeg-turbo-3.2.1 -B .build/jpeg -DCMAKE_BUILD_TYPE=Release -DENABLE_SHARED=OFF -DENABLE_STATIC=ON -DWITH_TURBOJPEG=OFF -DWITH_TOOLS=OFF -DWITH_TESTS=OFF -DWITH_SIMD=ON -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DCMAKE_INSTALL_PREFIX="$PWD/.build/jpeg-install"
"$cmake_bin" --build .build/jpeg -j 4
"$cmake_bin" --install .build/jpeg
cp .build/jpeg-install/include/{jpeglib.h,jconfig.h,jmorecfg.h} Packages/PostEngine/Sources/CPostJPEG/include/jpeg/
