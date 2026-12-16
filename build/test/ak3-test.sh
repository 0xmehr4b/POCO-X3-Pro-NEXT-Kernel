#!/usr/bin/env bash
# Install an AnyKernel3 zip the way recovery does (root, "anykernel.sh" from the unpacked
# zip), onto fake vayu partitions: loop devices linked at /dev/block/bootdevice/by-name/
# {boot,dtbo}, as in OrangeFox. Then check what was written:
#   boot: kernel == IMAGE, dtb == DTB, header (cmdline, versions) and ramdisk contents
#         unchanged from STOCK_BOOT;  dtbo: starts with DTBO.
# V7's zip fails here with "Unable to determine  partition" (pre-2024 AK3 variable names).
# Not covered: the update-binary wrapper (device check, recovery mounts).
#
# usage: ak3-test.sh ZIP STOCK_BOOT IMAGE DTB DTBO      (Linux x86_64, sudo; last line PASS)
set -euo pipefail
[ $# = 5 ] || { echo "usage: $0 ZIP STOCK_BOOT IMAGE DTB DTBO" >&2; exit 2; }
ZIP=$(realpath "$1") STOCK=$(realpath "$2") IMAGE=$(realpath "$3") DTB=$(realpath "$4") DTBO=$(realpath "$5")

# x86_64 build of the magiskboot that AK3 ships for arm64, from the official Magisk release
MAGISK_APK_URL=https://github.com/topjohnwu/Magisk/releases/download/v31.1/Magisk-v31.1.apk
MAGISK_APK_SHA=89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7
MB="$HOME/.cache/ak3-test/magiskboot"

for t in losetup cpio unzip; do
  command -v "$t" >/dev/null || sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq mount cpio unzip >/dev/null
done
if [ ! -x "$MB" ]; then
  mkdir -p "$(dirname "$MB")"
  curl -fsSL -o "$MB.apk" "$MAGISK_APK_URL"
  echo "$MAGISK_APK_SHA  $MB.apk" | sha256sum -c --quiet
  unzip -p "$MB.apk" lib/x86_64/libmagiskboot.so > "$MB"
  chmod 755 "$MB"; rm -f "$MB.apk"
fi

T=$(mktemp -d)
BN=/dev/block/bootdevice/by-name
LOOPS=()
cleanup() {
  local l
  for l in "${LOOPS[@]}"; do sudo losetup -d "$l" || true; done
  sudo rm -rf /dev/block/bootdevice "$T"
}
trap cleanup EXIT

part() {  # name size [image]: a block device of exactly SIZE bytes, holding IMAGE
  truncate -s "$2" "$T/$1.part"
  [ -z "${3:-}" ] || dd if="$3" of="$T/$1.part" conv=notrunc status=none
  local l; l=$(sudo losetup --show -f "$T/$1.part")
  LOOPS+=("$l")
  sudo ln -sf "$l" "$BN/$1"
}
sudo mkdir -p "$BN"
part boot $((128 * 1024 * 1024)) "$STOCK"   # vayu boot partition: 128 MiB
part dtbo $((32 * 1024 * 1024))             # only has to hold dtbo.img

mkdir "$T/ak" "$T/bin"
(cd "$T/ak" && unzip -q "$ZIP")
ln -s "$MB" "$T/bin/magiskboot"
# update-binary runs "ash anykernel.sh" as root from the unpacked zip with tools/ on PATH;
# here the x86_64 magiskboot stands in for tools/magiskboot and host tools for busybox.
rc=0
sudo env AKHOME="$T/ak" OUTFD=1 PATH="$T/bin:$PATH" bash -c 'cd "$AKHOME" && bash anykernel.sh' \
  > "$T/run.log" 2>&1 || rc=$?
{ grep -v '^ *\(ui_print\)\? *$' "$T/run.log" || true; } | sed 's/^/  ak3> /'
[ "$rc" = 0 ] || { echo "--- anykernel.sh exited $rc"; tail -20 "$T/run.log"; exit 1; }
if grep -q 'Aborting' "$T/run.log"; then echo "--- aborted"; exit 1; fi

sudo cat "$BN/boot" > "$T/boot-new.img"
mkdir "$T/new" "$T/old"
(cd "$T/new" && "$MB" unpack -h "$T/boot-new.img" >/dev/null 2>&1)
(cd "$T/old" && "$MB" unpack -h "$STOCK" >/dev/null 2>&1)
cmp "$T/new/kernel" "$IMAGE"
cmp "$T/new/dtb" "$DTB"
cmp "$T/new/header" "$T/old/header"
for d in new old; do
  (cd "$T/$d" && { "$MB" decompress ramdisk.cpio ramdisk.raw >/dev/null 2>&1 || cp ramdisk.cpio ramdisk.raw; })
done
python3 -I - "$T/old/ramdisk.raw" "$T/new/ramdisk.raw" <<'PY'
import sys
def entries(path):  # newc cpio: name -> (mode, uid, gid, rdev, data); mtime/inode ignored
    b, o, out = open(path, "rb").read(), 0, {}
    while True:
        assert b[o:o + 6] == b"070701", "not a newc cpio at %d" % o
        f = [int(b[o + 6 + 8 * i:o + 14 + 8 * i], 16) for i in range(13)]
        n = (o + 110 + f[11] + 3) & ~3
        name = b[o + 110:o + 110 + f[11] - 1].decode()
        if name == "TRAILER!!!":
            return out
        out[name] = (f[1], f[2], f[3], f[9], f[10], b[n:n + f[6]])
        o = (n + f[6] + 3) & ~3
old, new = entries(sys.argv[1]), entries(sys.argv[2])
diff = sorted(k for k in old.keys() | new.keys() if old.get(k) != new.get(k))
assert not diff, "ramdisk differs: %s" % diff[:10]
print("  ramdisk: %d entries identical" % len(old))
PY
sudo cmp -n "$(stat -c %s "$DTBO")" "$DTBO" "$BN/dtbo"
echo "PASS: partition found, kernel+dtb written, header+ramdisk unchanged, dtbo written"
