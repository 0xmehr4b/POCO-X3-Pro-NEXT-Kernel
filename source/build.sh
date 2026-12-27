#!/usr/bin/env bash
# Builds the NEXT kernel for POCO X3 Pro (vayu / bhima) on Debian or Ubuntu, x86_64.
# usage: bash build.sh [work folder]     needs about 10 GB of disk; 16 GB of RAM recommended
# AnymoreProject | Rebuilds by 0xmehr4b
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$(mkdir -p "${1:-next-build}" && cd "${1:-next-build}" && pwd)"
SRC="$WORK/kernel"; OUT="$WORK/out"; AK3="$WORK/AnyKernel3"; CLANG="$WORK/clang"

BASE=4ff97102d4c5a650fcfd2b065760a6aeeb53087d      # AnymoreProject/android_kernel_vayu, branch 17
NOMOUNT=d3eb2c9a233295f6cdc39916b0afbe4a8c379654   # maxsteeel/nomount, branch dev
ANYKERNEL=41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1 # osm0sis/AnyKernel3
CLANG_URL=https://github.com/Neutron-Toolchains/clang-build-catalogue/releases/download/06092026/neutron-clang-06092026.tar.zst

sudo apt-get update -qq
sudo apt-get install -y -qq bc bison binutils-aarch64-linux-gnu build-essential curl flex git \
  libelf-dev libssl-dev lz4 python3 zip zstd >/dev/null

fetch() { git init -q "$1"; git -C "$1" fetch -q --depth 1 "$2" "$3"; git -C "$1" checkout -qf FETCH_HEAD; git -C "$1" clean -qfdx; }
fetch "$SRC" https://github.com/AnymoreProject/android_kernel_vayu "$BASE"
fetch "$AK3" https://github.com/osm0sis/AnyKernel3 "$ANYKERNEL"
git -C "$SRC" apply --whitespace=nowarn "$HERE/next.patch"
# NoMount counts its commits for the version number, so it needs the full history
[ -d "$SRC/NoMount/.git" ] || git clone -q https://github.com/maxsteeel/nomount "$SRC/NoMount"
git -C "$SRC/NoMount" checkout -qf "$NOMOUNT"
[ -x "$CLANG/bin/clang" ] || { mkdir -p "$CLANG"; curl -fsSL "$CLANG_URL" | tar --zstd -xf - -C "$CLANG"; }

# the build time of the release. Image then differs from the released one only through
# hashes of the build path, which LTO puts into symbol names
export KBUILD_BUILD_USER=builder KBUILD_BUILD_HOST=AnymoreProject KBUILD_BUILD_VERSION=1
export KBUILD_BUILD_TIMESTAMP="${KBUILD_BUILD_TIMESTAMP:-Sun Dec 27 07:41:31 UTC 2026}"
export PATH="$CLANG/bin:$PATH"
cd "$SRC"
rm -rf "$OUT"
args=(O="$OUT" ARCH=arm64 CC=clang LD=ld.lld LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu-
  CLANG_TRIPLE=aarch64-linux-gnu- KAFLAGS="-fmacro-prefix-map=$SRC/="
  KSU_VERSION_OVERRIDE=33337 KSU_VERSION_TAG_OVERRIDE=v3.4.0-legacy)
make -s "${args[@]}" vayu_defconfig
make -s -j"$(nproc)" "${args[@]}" Image dtbs

dts="$OUT/arch/arm64/boot/dts/qcom"
cd "$AK3"
rm -rf ramdisk patch modules
cp "$HERE/anykernel.sh" "$HERE/banner" "$OUT/arch/arm64/boot/Image" .
cat "$dts"/{sm8150-v2-xiaomi,sm8150p-xiaomi,sm8150p-v2-xiaomi,sm8150-xiaomi}.dtb > dtb.img
python3 "$HERE/mkdtboimg.py" "$dts/vayu-sm8150-overlay.dtbo" dtbo.img
rm -f "$WORK/NEXT-vayu.zip"
zip -qr9 "$WORK/NEXT-vayu.zip" . -x '.git/*' '.github/*' README.md
sha256sum Image dtb.img dtbo.img
echo "Done: $WORK/NEXT-vayu.zip"
