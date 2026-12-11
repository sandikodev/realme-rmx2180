lpmake / lpunpack / lpdump / simg2img / img2simg binaries for the
trimmed-firmware build (see docs/guides/TRIMMED_FIRMWARE_RESEARCH.md).

Built locally 2026-12-11 from nmeum/android-tools 37.0.1:
  source tarball: https://github.com/nmeum/android-tools/releases/download/37.0.1/android-tools-37.0.1.tar.xz
  tarball SHA256: bf9647dd9cdfebf9540765c075c002b4a562bae911d226ef47be4db38a37cc03
Build notes:
  - apt deps: cmake g++ ninja-build libprotobuf-dev protobuf-compiler
    libusb-1.0-0-dev liblz4-dev zlib1g-dev libssl-dev libfmt-dev
    libpcre2-dev liblzma-dev libbrotli-dev libzstd-dev
  - system libfmt (10.1) is too old for vendored libbase (needs fmt/base.h);
    fmt 11.2.0 was built from source and installed to /usr/local first.
  - cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH=/usr/local
    cmake --build build -j4 --target lpmake lpunpack lpdump simg2img img2simg
    (target "mkbootimg" does not exist in 37.0.1; avbtool comes from tools/avb/)

These binaries are gitignored build artifacts; rebuild with the steps
above (or document your own provenance if you substitute binaries).

Source cache (restructure 2026-12-12, replaces the former
~/android-tools-build scratch dir):
  src/android-tools-37.0.1.tar.xz  SHA256 bf9647dd...c37cc03 (as above)
  src/fmt-11.2.0.zip               SHA256 203eb4e8aa0d746c62d8f903df58e0419e3751591bb53ff971096eaa0ebd4ec3
Extract the tarball to a scratch build dir inside this repo (e.g.
tools/android-lp/build-src/, gitignored) when rebuilding; do not
extract or build anywhere on the Windows host.
