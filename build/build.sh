#!/usr/bin/env bash
# NEXT V15 for POCO X3 Pro (vayu/bhima) - AnymoreProject | Rebuilds by 0xmehr4b
# Gated ladder build on a Debian/Ubuntu x86_64 host (16 cores and 32 GB RAM recommended).
# Needs ./patches/ next to this script and ./test/boot-stock.img (your own vayu boot image,
# header v2) for the zip install test.
#
#   TOOLCHAIN=neutron bash build.sh            # full ladder, zips in ~/vayu/v15-out-neutron
#   CORE=1 TOOLCHAIN=neutron bash build.sh     # one integration compile only
#
# Each rung is one commit group, one build, one gate and one zip:
#   r0  V6 source state, rebuilt only as the compiler-warning baseline (no zip)
#   r1  fixes: picks/r1 + own edits (edits.py r1)
#   r2  r1 + Linux 4.14.357+1..+17 brickports + picks/r2 (UFS, mm, sched)
#   r3  r2 + picks/r3 (SDE/KGSL commit path) + SDE evtlog configs off = V7 code
#   r4  r3 + own edits (edits.py r4): smb5 adapter allowance, binder log rate limit
#   r5  r4 + picks/r5 (Anymore 17-ksu procfs/smaps/IDA mainline backports) = V8
#   r6  r5 + V10: SuSFS upstream fixes, pstore compression off (boot error), adsprpc log rate limit
#   r7  r6 + V11: schedtune 8 groups, crDroid 12-15 picks, NoMount one-liners, thermal boost
#       overflow fix (KSU-Next PR #1786 fixes go in at step 5, so every rung has them) = fallback
#   r8m r7 + multi-gen LRU (default MGLRU=1, all 32 commits or none) = V11 main
#   r9  r8m + V12: device fixes (wcd-spi suspend, cp_qc30 log flood, camera BPS vote,
#       page-cluster 0, rmnet_perf/shs built), crDroid picks, uffd/LSE/KFENCE/stack-zero/HZ 300
#       (KSU-Next PR #1718 goes in at step 5) = V12 main
#   r10 r9 + V13: ramoops console zone (crash log), KFENCE deferrable without static keys,
#       HZ back to 100, crDroid 12-15..12-20 picks (dwc3 deadlock, UFS, KGSL, msm_bus, PSI,
#       IPA, HID), KGSL fault-handler and smb5 power-role hand-ports, SuSFS statics
#       renamed, no build path in the Image, download mode off (no crash-dump screen) = V13 main
#   r11 r10 + V14 own fixes: userfaultfd charges pages before they reach the LRU, dpcm_lock
#       irqsave, CPU erratum 1286807, crash log times and watchdog details, vmscan sign, UFS,
#       hid-sony; picks r1/032 and r1/048 dropped (r1/skip.txt)
#   r12 r11 + CIP 4.19 security/stability fixes (picks/r12), 11 hand-ports = V14 fallback
#   r13m r12 + MGLRU follow-up fixes = V14 main
#   r14 r13m + V15 USB gadget fixes (NCM packet bounds, FunctionFS ep0 hang) = V15 fallback
#   r15 r14 + process_madvise (MADV_COLD, MADV_PAGEOUT) and process_mrelease, which Android 17
#       uses to shrink cached apps and to free killed ones = V15 main
#   r15s r15 + Shadow Call Stack (separate zip)
# Compiler: TOOLCHAIN=aosp21 (AOSP clang 21.0.0 r563880c, the ROM kernel's compiler, default),
# neutron (Neutron-Clang 06092026) or aosp22 (AOSP clang 22.0.2 r596125). With a non-default
# compiler the main source (r15) is also built with aosp21 (r15c21).
#
# V8 also fixes the zip itself: V7's anykernel.sh used the pre-2024 lowercase AnyKernel3
# variables (block=, $ramdisk), which AK3 41f04bdb no longer reads, so recovery aborted with
# "Unable to determine  partition". Every zip is now installed onto fake partitions
# (test/ak3-test.sh) before it is published.
#
# A pick is applied only if it applies with exact context (git apply --check);
# otherwise it is logged and skipped, never forced. If a rung fails to build, or
# adds a compiler warning, the picks touching the offending files are reverted and
# the rung is rebuilt. Own edits are never reverted: their failure is fatal.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATCHES="$HERE/patches"
[ -d "$PATCHES" ] || PATCHES="$(cd "$HERE/.." && pwd)/patches"   # repo layout: patches/ next to build/
PICKS="$PATCHES/picks"
WORK="${WORK:-$HOME/vayu}"
SRC="$WORK/next"
TOOLCHAIN="${TOOLCHAIN:-aosp21}"   # aosp21 | neutron | aosp22
case "$TOOLCHAIN" in
  aosp21) CLANG="$WORK/clang" ;;
  aosp22) CLANG="$WORK/clang22" ;;
  neutron) CLANG="$WORK/neutron" ;;
  *) echo "unknown TOOLCHAIN=$TOOLCHAIN" >&2; exit 1 ;;
esac
CLANG21="$WORK/clang"
AK3="$WORK/AnyKernel3"
OUT="$WORK/out"
NM="$WORK/nomount"
KSU="$WORK/KernelSU-Next"
DIST="$WORK/v15-out${CORE:+-core}-$TOOLCHAIN"
STOCK_BOOT="$HERE/test/boot-stock.img"
LOGS="$DIST/logs"

# Pins: the V12 pins, re-checked 2026-12-24. NoMount stays on the V12 driver (protocol 23):
# v2.4.0 (12-17) has open bootloop reports (#145, #152) and fixes still landing daily.
KERNEL_REPO="https://github.com/AnymoreProject/android_kernel_vayu"
KERNEL_SHA="4ff97102d4c5a650fcfd2b065760a6aeeb53087d"   # 17 rebased 12-03: = old pin + freezer fix
LOS_REPO="https://github.com/LineageOS/android_kernel_qcom_sm8150"
LOS_SHA="6513d2ab84"
KSU_REPO="https://github.com/KernelSU-Next/KernelSU-Next"
KSU_SHA="e3292239f3b8"   # UAPI 5 (legacy, ported from dev 3.4.2) = manager v3.4.2
NM_REPO="https://github.com/maxsteeel/nomount"
NM_SHA="c803cbf0ad"          # dev: v2.3.1 + #130, #131, rebind fix, #133 shutdown-panic fix
AK3_REPO="https://github.com/osm0sis/AnyKernel3"
AK3_SHA="41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1"
NEUTRON_URL="https://github.com/Neutron-Toolchains/clang-build-catalogue/releases/download/06092026/neutron-clang-06092026.tar.zst"
# r8m (default MGLRU=1): Anymore branch mglru, its 32 non-merge commits over the base
MGLRU_SHA="b547512f3c9953be907426b6c3bbf5ff6abc9fa9"
MGLRU_BASE="694585a55caa3e1873c889ab3aa1c47d93144fad"

# Brickports: Anymore 16-brickports, exclusive start (last LineageOS commit
# under the series) .. "Linux 4.14.357+17". 377 commits, 17 of them markers.
BRICK_FROM="ba46f4ebf40c9d50487a598ebe01aeda98118ffb"
BRICK_TO="a2b4c3039bcc868d67b80b38ec408ce529241095"

# V3-V6 shipped these exact blobs.
V6_DTB_SHA="127c07ff6fc266535e7d16d0bdc04101811bf6d3f5b3cd8ef6339d48327a9441"
V6_DTBO_SHA="f73e326ad3b0b872eaf69b893cc76b4cd5cdfd248a3612b0a98b3f99549bfb63"

export KBUILD_BUILD_USER="builder"
export KBUILD_BUILD_HOST="AnymoreProject"
STAMP="$(date -u +%Y%m%d-%H%M)"
G=(git -c user.email=b@local -c user.name=builder)

step() { printf '\n==== %s\n' "$*"; }
die()  { printf '\nFATAL: %s\n' "$*" >&2; exit 1; }
# upstream values: ptrace_stop() leaves with true, get_signal() with false
freezer_ok() {
  awk '/^static void ptrace_stop\(/{f="p"} /^(int|bool) get_signal\(/{f="g"} /^}/{f=""}
       f=="p"&&/cgroup_leave_frozen\(true\)/{p=1} f=="g"&&/cgroup_leave_frozen\(false\)/{g=1}
       END{exit !(p&&g)}' "$SRC/kernel/signal.c"
}

[ -d "$PATCHES/kernel" ] || die "patch series not found at $PATCHES/kernel"
[ -d "$PATCHES/wiring" ] || die "V10 patches not found at $PATCHES/wiring"
[ -f "$PATCHES/mglru/mglru-port.patch" ] || die "V14 MGLRU patch missing"
[ "$(ls "$PATCHES"/android17/000[12]-*.patch | wc -l)" = 2 ] || die "V15 patches missing"
for r in r1 r2 r3 r5 r7 r9 r10 r12; do [ -d "$PICKS/$r" ] || die "pick set $PICKS/$r missing"; done
[ -f "$STOCK_BOOT" ] || die "zip test input $STOCK_BOOT missing"
rm -rf "$DIST"; mkdir -p "$LOGS"

step "0. host"
nproc; free -g | head -2; df -h "$HOME" | tail -1

step "1. packages"
if ! command -v ccache >/dev/null 2>&1 || ! command -v dtc >/dev/null 2>&1; then
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    bc bison build-essential binutils-aarch64-linux-gnu ccache cpio curl \
    device-tree-compiler flex git git-lfs kmod libelf-dev libssl-dev lz4 python3 \
    rsync unzip xz-utils zip zstd >/dev/null
fi
mkdir -p "$WORK"

step "1b. upstream patches fetched by hash"
fetch_patch() {  # $1 output file, $2 github repo, $3 full commit hash
  [ -s "$1" ] || curl -fsSL --retry 3 "https://github.com/$2/commit/$3.patch" -o "$1" || die "cannot fetch $3"
  grep -q "^From $3 " "$1" || die "$1 is not commit $3"
}
fetch_patch "$PATCHES/kernel/0008-dsi-staging-refresh-rate.patch" yaap/kernel_xiaomi_vayu e7786dc3141b9a455a1aba4715ad49a5ee04cbca
fetch_patch "$PICKS/r9/006-crd-36667d3da5.patch" crdroidandroid/android_kernel_xiaomi_sm8150 36667d3da5c3ac5a9b0e1e6be7f3869805fb348e
# Linux 4.19 CIP (still maintained): the commits listed in picks/r12/cip.txt
[ -d "$WORK/cip.git" ] || git clone -q --bare --single-branch -b linux-4.19.y-st --shallow-since=2026-07-28 \
  https://git.kernel.org/pub/scm/linux/kernel/git/cip/linux-cip.git "$WORK/cip.git"
while read -r n sha _; do
  git -C "$WORK/cip.git" format-patch -1 --stdout "$sha" > "$PICKS/r12/$n-cip-${sha:0:10}.patch" || die "cannot get $sha"
done < "$PICKS/r12/cip.txt"
[ "$(ls "$PICKS"/r12/*-cip-*.patch | wc -l)" = 126 ] || die "expected 126 CIP patches"

step "2. toolchain: $TOOLCHAIN"
# The crDroid mirrors keep the binaries in Git LFS: a plain clone leaves pointer
# files and clang dies with "exec format error".
fetch_lfs_clang() {  # $1 dir, $2 repo, $3 branch
  [ -d "$1/.git" ] || GIT_LFS_SKIP_SMUDGE=1 git clone -q --depth 1 -b "$3" "$2" "$1"
  (cd "$1" && git lfs install --local >/dev/null && git lfs pull)
}
fetch_toolchain() {  # $1 = aosp21 | aosp22 | neutron
  case "$1" in
    aosp21) fetch_lfs_clang "$WORK/clang" \
      https://gitlab.com/crdroidandroid/android_prebuilts_clang_host_linux-x86_clang-r563880c 17.0 ;;
    aosp22) fetch_lfs_clang "$WORK/clang22" \
      https://gitlab.com/crdroidandroid/android_prebuilts_clang_host_linux-x86_clang-r596125 16.0 ;;
    neutron) if [ ! -x "$WORK/neutron/bin/clang" ]; then
        mkdir -p "$WORK/neutron"
        curl -fsSL "$NEUTRON_URL" | tar --zstd -xf - -C "$WORK/neutron"
      fi ;;
  esac
}
fetch_toolchain "$TOOLCHAIN"
export PATH="$CLANG/bin:/usr/lib/ccache:$PATH"
cd "$WORK"
"$CLANG/bin/clang" --version 2>&1 | grep -q 'clang version' || die "clang unusable ($TOOLCHAIN)"
clang --version | head -1

step "3. kernel tree: Anymore 17 @ $KERNEL_SHA + LineageOS lineage-20 @ $LOS_SHA"
[ -d "$SRC/.git" ] || git clone -q "$KERNEL_REPO" "$SRC"
cd "$SRC"
git cherry-pick --abort >/dev/null 2>&1 || true
git am --abort >/dev/null 2>&1 || true
git revert --abort >/dev/null 2>&1 || true
git reset -q --hard
git clean -qfdx
# The pin is not reachable from branch 17 any more, so fetch it by FULL sha.
git fetch -q origin "$KERNEL_SHA"
git checkout -qB v7 "$KERNEL_SHA"
git remote add los "$LOS_REPO" 2>/dev/null || git remote set-url los "$LOS_REPO"
git fetch -q los lineage-20
"${G[@]}" merge -q --no-edit "$LOS_SHA"
"${G[@]}" tag -f base-v9 >/dev/null
# V9: SuSFS 2.4.0 + procfs/IDA/path_umount mainline backports, 18 cherry-picks from 17-ksu
git fetch -q origin 17-ksu
for c in 8d78fcda19 be70103c59 1d794a302f 5ca556cd19 a383c606d9 9f8e35d2c9 d1fb05db68 \
         6864b2d148 b7b6801e72 d7ccbb7811 5d2b029d06 20b2e87f5f 3daac91895 fd99d59266 \
         d0f197d372 f534cef060 43121b60c1 f7f4b174eb; do
  "${G[@]}" cherry-pick -x "$c" >/dev/null 2>&1 || die "V9 cherry-pick $c failed"
done
grep -q 'SUSFS_VERSION "v2.4.0"' include/linux/susfs.h || die "base is not SuSFS 2.4.0"
freezer_ok || die "base lacks the cgroup freezer fix (kernel/signal.c)"
git log --oneline -1

step "4. kernel patches (V9: susfs 2.4.0 from base; skip 0002 susfs2.3.0 and 0007 ctime)"
cd "$SRC"
ap() { echo "-- $(basename "$1")"; git apply --index --whitespace=nowarn "$1" \
  || git apply --3way --whitespace=nowarn "$1" || die "failed to apply $1"; }
ap "$(ls "$PATCHES"/kernel/0001-*.patch)"
ap "$PATCHES/wiring/0001b-ksu-wiring.patch"
ap "$PATCHES/wiring/0002-ksu-manual-hooks.patch"
ap "$(ls "$PATCHES"/kernel/0003-*.patch)"
grep -q 'ksu_handle_newfstat_ret(&fd, &statbuf);' fs/stat.c || die "Patch A fstat hook missing (KSU #1732)"
for p in 0004 0005 0006 0008; do ap "$(ls "$PATCHES"/kernel/$p-*.patch)"; done
# SuSFS 2.4.0 deprecated its own try_umount; KSU-Next native ksu_handle_umount replaces it
scripts/config --file arch/arm64/configs/vayu_defconfig -d KSU_SUSFS_TRY_UMOUNT
"${G[@]}" commit -qm "V10 kernel patches: 0001, KSU wiring+hooks, 0003-0008 (no 0002/0007)"

step "5. KernelSU-Next legacy @ $KSU_SHA (full history for the version code)"
if [ ! -d "$KSU/.git" ]; then
  git clone -q -b legacy "$KSU_REPO" "$KSU"
fi
cd "$KSU"
git reset -q --hard
git clean -qfdx
git fetch -q origin legacy
git checkout -qB v7 "$KSU_SHA"
# V10: legacy fixes that keep UAPI 5 (0b17f242 preinit and d6756f38 need UAPI 6: not taken;
# 222fbdb1 is a duplicate of 465490a2)
for c in 465490a2 3c8a76e7 50b584bb 4ba4b60f afa7a23e dc0cd4a7; do
  "${G[@]}" cherry-pick -x "$c" >/dev/null 2>&1 || die "KSU fix $c failed"
done
# V11: legacy fixes from KSU-Next PR #1786 (open, base legacy). Its top commit b917a56439
# raises UAPI to 7 and is not taken; ac1f8bcb26/ddfda95ad4 (features) and 0fb33e8d64
# (5.14+ only) neither. 1dce43f73f fixes a NULL free_mark on 4.12+ fsnotify.
git fetch -q origin "+refs/pull/1786/head:refs/remotes/origin/pr1786"
for c in 1dce43f73f 6df6a1e8c1 d0986dbb4b c54c2eee88 2d5b40c1ae c9c6fa12c0; do
  "${G[@]}" cherry-pick -x "$c" >/dev/null 2>&1 || die "KSU PR #1786 fix $c failed"
done
grep -q '\.free_mark = m_free' kernel/manager/pkg_observer.c || die "KSU free_mark fix missing"
# V12: KSU-Next PR #1718 - no per-thread pr_info under tasklist_lock (multi-second stall
# when toggling superuser on a device with thousands of threads)
git fetch -q origin "+refs/pull/1718/head:refs/remotes/origin/pr1718"
"${G[@]}" cherry-pick -x ace624c2a3 >/dev/null 2>&1 || die "KSU PR #1718 ace624c2a3 failed"
grep -q 'marked: %u, unmarked: %u' kernel/hook/hook_manager.c || die "KSU PR #1718 missing"
grep -q 'KERNEL_SU_UAPI_VERSION 5' uapi/supercall.h || die "KSU core is not UAPI 5 (manager v3.4.2 needs 5)"
for p in "$PATCHES"/KernelSU-Next/0*.patch; do
  echo "-- $(basename "$p")"
  git apply --index --whitespace=nowarn "$p" \
    || git apply --3way --whitespace=nowarn "$p" \
    || die "failed to apply $p"
done
# V9 bridge fix: 2.4.0 dropped CMD_SUSFS_ADD_SUS_MEMFD; 0x60030 is now SET_PRIORITY_UID_FILTER,
# and SET_SUS_PATH_UID_FILTER (0x55554) is new. Edit source (no diff-header math).
BF="$(grep -rl 'susfs_add_sus_memfd(arg)' kernel/ | head -1)"
[ -n "$BF" ] || die "bridge: susfs_add_sus_memfd branch not found"
python3 -I - "$BF" <<'PY'
import sys
f=sys.argv[1]; s=open(f,encoding="utf-8").read()
old="\t\tif (cmd == CMD_SUSFS_ADD_SUS_MEMFD)\n\t\t\treturn susfs_add_sus_memfd(arg);\n"
new=("\t\tif (cmd == CMD_SUSFS_SET_PRIORITY_UID_FILTER) {\n"
     "\t\t\tsusfs_set_priority_uid_filter(arg);\n\t\t\treturn 0;\n\t\t}\n"
     "\t\tif (cmd == CMD_SUSFS_SET_SUS_PATH_UID_FILTER) {\n"
     "\t\t\tsusfs_set_sus_path_uid_filter(arg);\n\t\t\treturn 0;\n\t\t}\n")
assert s.count(old)==1, "SUS_MEMFD branch count=%d"%s.count(old)
open(f,"w",encoding="utf-8").write(s.replace(old,new))
PY
KSU_COUNT="$(git rev-list --count HEAD)"
echo "KernelSU-Next commits: $KSU_COUNT"
rm -rf "$SRC/drivers/kernelsu"
cp -a "$KSU/kernel" "$SRC/drivers/kernelsu"
# kernel/include/uapi is a symlink to the repo's top-level uapi/, so it dangles
# once kernel/ is copied out of the repo: 'uapi/feature.h' file not found.
rm -rf "$SRC/drivers/kernelsu/include/uapi"
cp -a "$KSU/uapi" "$SRC/drivers/kernelsu/include/uapi"
[ -f "$SRC/drivers/kernelsu/include/uapi/feature.h" ] || die "uapi headers missing"

step "6. NoMount kernel side @ $NM_SHA"
if [ ! -d "$NM/.git" ]; then
  git clone -q "$NM_REPO" "$NM"
fi
cd "$NM"
git fetch -q origin
git checkout -qB v7 "$NM_SHA"
cd "$SRC"
bash "$NM/kernel/setup.sh" || die "nomount setup.sh failed"
# setup.sh clones its own copy into $SRC/NoMount at the latest TAG; re-point it.
[ -d "$SRC/NoMount/.git" ] || die "setup.sh did not create $SRC/NoMount"
cd "$SRC/NoMount"
git fetch -q origin
git checkout -q "$NM_SHA"
grep -q 'nm_unwrap_virtual_backing' kernel/src/nomount.c \
  || die "nomount source is not at $NM_SHA (nm_unwrap_virtual_backing missing)"
if grep -q 'pinned_dentry' kernel/src/nomount.c; then die "NoMount #133 fix missing"; fi

step "7. V6 source edits"
cd "$SRC"
python3 -I "$HERE/edits.py" v6 || die "V6 source edits failed"
if grep -rn 'disp_rdump' arch/arm64/boot/dts/; then die "disp_rdump still referenced"; fi
git add -A
"${G[@]}" commit -qm "V6 state: KSU-Next, NoMount, V4-V6 edits"
"${G[@]}" tag -f v6-state >/dev/null
# KernelSU-Next and NoMount are plain copies inside this repo now; every later
# commit is a pick or an own edit, which is what the culprit search relies on.

# ---------------------------------------------------------------- helpers

MAKE_ARGS=(O="$OUT" ARCH=arm64 CC=clang LD=ld.lld LLVM=1 LLVM_IAS=1
  CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu-
  KSU_VERSION_OVERRIDE=33329 KSU_VERSION_TAG_OVERRIDE=v3.4.0-legacy
  KAFLAGS="-fmacro-prefix-map=$SRC/=")
# V13: KAFLAGS maps the source path in assembly too (__FILE__ in entry.S was the last
# build path left in the V12 Image; C files already get -fmacro-prefix-map).
# drivers/kernelsu is a plain copy inside the kernel's own git repo, so without
# the two overrides KernelSU-Next falls back to version 1 / tag v0.0.1, which the
# manager rejects. 33329 / v3.4.0-legacy is what V3-V6 shipped.

OWN_COMMITS=""      # own edit commits of the current ladder: never reverted
DONE_REVERTS=""     # picks already reverted and the revert commits themselves

defconfig() {
  cd "$SRC"
  rm -f "$OUT/.config"; mkdir -p "$OUT"
  make -s "${MAKE_ARGS[@]}" vayu_defconfig
  local s
  for s in CONFIG_KSU=y CONFIG_KSU_MANUAL_HOOK=y CONFIG_KSU_SUSFS=y CONFIG_NOMOUNT=y; do
    grep -qx "$s" "$OUT/.config" || die "missing $s in generated .config"
  done
  if grep -qx 'CONFIG_KPROBES=y' "$OUT/.config"; then die "KPROBES is on; manual hooks expect it off"; fi
}

# normalised warning set of a make log: "path: warning: text [-Wflag]"
warnings_of() {
  grep -E 'warning: ' "$1" \
    | sed -E "s#^$SRC/##; s#^\.\./##; s#^([^: ]+):[0-9]+:[0-9]+: #\1: #" \
    | sort -u || true
}

# files named in compiler/linker errors of a make log
error_files() {
  {
    grep -E '^[^ :]+:[0-9]+:[0-9]+: (fatal )?error: ' "$1" | cut -d: -f1
    grep -E '>>> referenced by ' "$1" | sed -E 's/.*referenced by ([^ ]+).*/\1/'
    grep -E '^make\[[0-9]+\]: \*\*\* \[[^]]+\.o\] Error' "$1" \
      | sed -E 's/.*\[([^]]*: )?([^] :]+)\.o\].*/\2.c/'
  } | sed -E "s#^$SRC/##; s#^\.\./##; s#^$OUT/##" | sort -u
}

# pick commits of this rung that touch any of the given files
culprits() {
  local rbase="$1"; shift
  local f c
  for f in "$@"; do
    # basename-only paths from lld: match by name anywhere
    if [[ "$f" != */* ]]; then
      git log --format=%H "$rbase"..HEAD -- "*/$f" "$f"
    else
      git log --format=%H "$rbase"..HEAD -- "$f"
    fi
  done | sort -u | while read -r c; do
    case " $DONE_REVERTS " in *" $c "*) continue ;; esac
    case " $OWN_COMMITS " in *" $c "*) echo "OWN $c" ;; *) echo "$c" ;; esac
  done
}

run_make() {  # $1 = rung
  cd "$SRC"
  export KBUILD_BUILD_TIMESTAMP="$(date -u '+%a %b %e %H:%M:%S UTC %Y')"
  local rc t0=$SECONDS
  set +e
  make -j"$(nproc)" "${MAKE_ARGS[@]}" Image dtbs > "$LOGS/make-$1.log" 2>&1
  rc=$?
  set -e
  tail -3 "$LOGS/make-$1.log"
  echo "  make $1: rc=$rc, $((SECONDS - t0)) s"
  return $rc
}

# build a rung; on error or new warning revert the responsible picks and retry
build_rung() {  # $1 = rung, $2 = commit the rung started from
  local r="$1" rbase="$2" attempt files bad c own
  for attempt in 1 2 3 4 5 6; do
    echo "-- build $r, attempt $attempt"
    if run_make "$r"; then
      [ -f "$OUT/arch/arm64/boot/Image" ] || die "$r: no Image produced"
      warnings_of "$LOGS/make-$r.log" > "$LOGS/warnings-$r.txt"
      comm -13 "$LOGS/warnings-r0.txt" "$LOGS/warnings-$r.txt" > "$LOGS/new-warnings-$r.txt"
      [ -s "$LOGS/new-warnings-$r.txt" ] || return 0
      echo "-- $r: new compiler warnings:"; sed 's/^/   /' "$LOGS/new-warnings-$r.txt"
      mapfile -t files < <(cut -d: -f1 "$LOGS/new-warnings-$r.txt" | sort -u)
      bad="new warning"
    else
      mapfile -t files < <(error_files "$LOGS/make-$r.log")
      echo "-- $r: build failed; error files: ${files[*]:-none found}"
      grep -nE 'error:|undefined symbol|Error [0-9]' "$LOGS/make-$r.log" | head -20
      bad="build error"
    fi
    [ "${#files[@]}" -gt 0 ] || die "$r: $bad with no attributable file (see $LOGS/make-$r.log)"
    mapfile -t cs < <(culprits "$rbase" "${files[@]}")
    own="$(printf '%s\n' "${cs[@]}" | grep '^OWN ' || true)"
    [ -z "$own" ] || die "$r: $bad in a file changed by an own edit (${own}); fix the edit"
    [ "${#cs[@]}" -gt 0 ] || die "$r: $bad in ${files[*]}, but no pick of this rung touches it"
    for c in $(git rev-list --reverse "$rbase"..HEAD | tac); do
      if printf '%s\n' "${cs[@]}" | grep -qx "$c"; then
        echo "   revert $(git log -1 --format='%h %s' "$c")"
        printf 'REVERTED(%s) %s %s\n' "$bad" "$(git log -1 --format='%h' "$c")" \
          "$(git log -1 --format='%s' "$c")" >> "$LOGS/picks-$r.log"
        "${G[@]}" revert --no-edit "$c" >/dev/null || die "$r: revert of $c conflicts"
        DONE_REVERTS="$DONE_REVERTS $c $(git rev-parse HEAD)"
      fi
    done
  done
  die "$r: still failing after 6 attempts"
}

# apply one patch file with exact context, or log why not
apply_patch_file() {  # $1 = rung, $2 = patch file
  local r="$1" f="$2" id
  id="$(basename "$f" .patch)"
  if [ -f "$PICKS/$r/skip.txt" ] && grep -q "^${id##*-}" "$PICKS/$r/skip.txt"; then
    echo "SKIPPED(listed) $id" >> "$LOGS/picks-$r.log"; return 0
  fi
  if git apply --check "$f" 2>/dev/null; then
    if "${G[@]}" am -q --keep-cr "$f" >/dev/null 2>&1; then
      echo "APPLIED $id $(git log -1 --format=%s)" >> "$LOGS/picks-$r.log"
    else
      git am --abort >/dev/null 2>&1 || true
      echo "SKIPPED(am failed) $id" >> "$LOGS/picks-$r.log"
    fi
  elif git apply --check -R "$f" 2>/dev/null; then
    echo "PRESENT $id" >> "$LOGS/picks-$r.log"
  else
    echo "SKIPPED(not clean) $id $(grep -m1 '^Subject:' "$f" | cut -c10-90)" >> "$LOGS/picks-$r.log"
  fi
}

apply_picks() {  # $1 = rung
  local f
  for f in "$PICKS/$1"/[0-9]*.patch; do apply_patch_file "$1" "$f"; done
}

apply_brickports() {
  local c subj files
  git fetch -q origin "$BRICK_TO"
  git merge-base --is-ancestor "$BRICK_FROM" "$BRICK_TO" || die "brickport range is not linear"
  for c in $(git rev-list --reverse --no-merges "$BRICK_FROM..$BRICK_TO"); do
    subj="$(git log -1 --format=%s "$c")"
    if [[ "$subj" == "Linux 4.14.357"* ]]; then
      echo "MARKER ${c:0:10} $subj" >> "$LOGS/picks-r2.log"; continue
    fi
    if [ -f "$PICKS/r2/skip.txt" ] && grep -q "^${c:0:10}" "$PICKS/r2/skip.txt"; then
      echo "SKIPPED(listed) ${c:0:10} $subj" >> "$LOGS/picks-r2.log"; continue
    fi
    files="$(git diff-tree --no-commit-id --name-only -r "$c")"
    if ! grep -qv '^arch/arm/' <<<"$files"; then
      echo "SKIPPED(arm32 only) ${c:0:10} $subj" >> "$LOGS/picks-r2.log"; continue
    fi
    if git diff-tree -p --binary "$c" | git apply --check 2>/dev/null; then
      if "${G[@]}" cherry-pick -x "$c" >/dev/null 2>&1; then
        echo "APPLIED brick ${c:0:10} $subj" >> "$LOGS/picks-r2.log"
      else
        git cherry-pick --abort >/dev/null 2>&1 || true
        echo "SKIPPED(cherry-pick failed) ${c:0:10} $subj" >> "$LOGS/picks-r2.log"
      fi
    elif git diff-tree -p --binary "$c" | git apply --check -R 2>/dev/null; then
      echo "PRESENT brick ${c:0:10} $subj" >> "$LOGS/picks-r2.log"
    else
      echo "SKIPPED(not clean) ${c:0:10} $subj" >> "$LOGS/picks-r2.log"
    fi
  done
}

commit_own() {  # $1 = message
  git add -A
  "${G[@]}" commit -qm "V7 own: $1"
  OWN_COMMITS="$OWN_COMMITS $(git rev-parse HEAD)"
}

images() {  # $1 = rung: dtb.img / dtbo.img like V3-V6
  local d="$OUT/arch/arm64/boot/dts/qcom" x
  # concatenation order confirmed blob-by-blob against V4
  local dtbs="sm8150-v2-xiaomi.dtb sm8150p-xiaomi.dtb sm8150p-v2-xiaomi.dtb sm8150-xiaomi.dtb"
  for x in $dtbs; do [ -f "$d/$x" ] || die "missing $x"; done
  (cd "$d" && cat $dtbs) > "$DIST/dtb-$1.img"
  [ -f "$d/vayu-sm8150-overlay.dtbo" ] || die "no vayu-sm8150-overlay.dtbo"
  python3 -I "$HERE/mkdtboimg.py" "$d/vayu-sm8150-overlay.dtbo" "$DIST/dtbo-$1.img" \
    || die "dtbo packing failed"
  cp "$OUT/arch/arm64/boot/Image" "$DIST/Image-$1"
}

check() { printf '  %-50s %s\n' "$1" "$2"; }

apply_r6() {  # V10 own changes, never reverted
  local p
  cd "$SRC"
  for p in "$PATCHES"/wiring/0010*.patch "$PATCHES"/wiring/0011*.patch; do
    echo "-- $(basename "$p")"
    git apply --index --whitespace=nowarn "$p" || die "r6: $(basename "$p") does not apply"
    "${G[@]}" commit -qm "V10 own: $(grep -m1 '^Subject:' "$p" | sed -E 's/^Subject: (\[PATCH[^]]*\] )?//')"
    OWN_COMMITS="$OWN_COMMITS $(git rev-parse HEAD)"
  done
  python3 -I "$HERE/edits.py" r6 || die "r6 own edits failed"
  # pstore: the buffer was allocated before the compressor existed (boot error, dumps
  # were already uncompressed); compression off keeps that behaviour without the error
  scripts/config --file arch/arm64/configs/vayu_defconfig \
    -d PSTORE_ZLIB_COMPRESS -d PSTORE_ZLIB_COMPRESS_DEFAULT
  commit_own "r6 V10: adsprpc log rate limit, pstore compression off"
}

apply_r7() {  # V11: picks (may be skipped) + own edits (never reverted)
  cd "$SRC"
  apply_picks r7
  python3 -I "$HERE/edits.py" r7 || die "r7 own edits failed"
  commit_own "r7 V11: schedtune 8 groups, NoMount e8af5331e7 + 79ed62193d, thermal boost overflow"
}

apply_mglru() {  # Anymore mglru branch, all 32 commits or none
  local c
  cd "$SRC"
  git fetch -q origin "$MGLRU_SHA"
  mapfile -t MG < <(git rev-list --reverse --no-merges "$MGLRU_BASE".."$MGLRU_SHA")
  [ "${#MG[@]}" = 32 ] || die "mglru: expected 32 MGLRU commits, got ${#MG[@]}"
  for c in "${MG[@]}"; do
    "${G[@]}" cherry-pick -x "$c" >/dev/null 2>&1 || die "mglru: pick $c failed"
  done
  scripts/config --file arch/arm64/configs/vayu_defconfig -e LRU_GEN -e LRU_GEN_ENABLED -d LRU_GEN_STATS
  commit_own "r8m V11: enable multi-gen LRU"
}

apply_r9() {  # V12: picks (may be skipped) + own edits and config (never reverted)
  cd "$SRC"
  apply_picks r9
  python3 -I "$HERE/edits.py" r9 || die "r9 own edits failed"
  scripts/config --file arch/arm64/configs/vayu_defconfig \
    -e USERFAULTFD -e ARM64_LSE_ATOMICS \
    -e KFENCE --set-val KFENCE_SAMPLE_INTERVAL 500 --set-val KFENCE_NUM_OBJECTS 63 \
    -d INIT_STACK_NONE -d INIT_STACK_ALL_PATTERN -e INIT_STACK_ALL_ZERO \
    -d HZ_100 -d HZ_250 -d HZ_1000 -e HZ_300 --set-val HZ 300
  commit_own "r9 V12: wcd-spi vote, cp_qc30 logs, BPS vote, page-cluster 0, techpack/data, lz4 x6, uffd/LSE/KFENCE/stack-zero/HZ300"
}

r9_config_ok() {  # .config of r9-family rungs (r10 moves HZ back to 100)
  local s hz=300
  [ "$R10_APPLIED" = 1 ] && hz=100
  for s in CONFIG_USERFAULTFD=y CONFIG_ARM64_LSE_ATOMICS=y CONFIG_KFENCE=y CONFIG_KFENCE_SAMPLE_INTERVAL=500 \
           CONFIG_INIT_STACK_ALL_ZERO=y CONFIG_HZ_$hz=y CONFIG_HZ=$hz CONFIG_RMNET_PERF=y CONFIG_RMNET_SHS=y \
           'CONFIG_LOCALVERSION="-perf"' CONFIG_LRU_GEN_ENABLED=y; do
    grep -qx "$s" "$OUT/.config" || die "r9: $s not in .config"
  done
}

R10_APPLIED=0
apply_r10() {  # V13: picks (may be skipped) + own edits and config (never reverted)
  cd "$SRC"
  apply_picks r10
  python3 -I "$HERE/edits.py" r10 || die "r10 own edits failed"
  # HZ back to 100 (V10 and stock value: one of the V12-only changes around the 12-21
  # watchdog resets, never measured on its own); KFENCE no longer wakes idle CPUs
  scripts/config --file arch/arm64/configs/vayu_defconfig \
    -d HZ_300 -d HZ_250 -d HZ_1000 -e HZ_100 --set-val HZ 100 \
    -d KFENCE_STATIC_KEYS -e KFENCE_DEFERRABLE
  commit_own "r10 V13: ramoops console, download mode off, KGSL fault ref, smb5 power-role lock, KFENCE deferrable, HZ 100, SuSFS statics"
  R10_APPLIED=1
}

r10_config_ok() {  # .config of r10-family rungs
  local s
  for s in CONFIG_HZ_100=y CONFIG_HZ=100 CONFIG_KFENCE=y CONFIG_KFENCE_DEFERRABLE=y \
           CONFIG_PSTORE=y CONFIG_PSTORE_RAM=y CONFIG_PSTORE_CONSOLE=y CONFIG_PSTORE_PMSG=y; do
    grep -qx "$s" "$OUT/.config" || die "r10: $s not in .config"
  done
  grep -qx '# CONFIG_KFENCE_STATIC_KEYS is not set' "$OUT/.config" || die "r10: KFENCE static keys still on"
}

apply_r11() {  # V14: own fixes (never reverted)
  cd "$SRC"
  python3 -I "$HERE/edits.py" r11 || die "r11 own edits failed"
  # big cores are 51df804e, inside the affected range of arch/arm64/kernel/cpu_errata.c
  scripts/config --file arch/arm64/configs/vayu_defconfig -e ARM64_ERRATUM_1286807
  commit_own "r11 V14: uffd charge order, dpcm irqsave, erratum 1286807, crash log times, watchdog details, vmscan, ufs, hid-sony"
}

apply_r12() {  # V14: reviewed picks (all must apply) + hand-ports (never reverted)
  cd "$SRC"
  apply_picks r12
  if grep -vE '^(APPLIED|PRESENT) ' "$LOGS/picks-r12.log"; then die "r12: a reviewed pick did not apply"; fi
  python3 -I "$HERE/edits.py" r12 || die "r12 hand-ports failed"
  commit_own "r12 V14: rmnet, qrtr, glink, ALSA pcm, f2fs, fib6, fcntl, leds, f_midi hand-ports"
}

apply_r13m() {  # V14: MGLRU follow-up fixes (never reverted)
  cd "$SRC"
  git apply --index --whitespace=nowarn "$PATCHES/mglru/mglru-port.patch" || die "r13m: MGLRU patch does not apply"
  commit_own "r13m V14: MGLRU follow-up fixes"
}

apply_v15() {  # $1 = patch number, $2 = message (never reverted)
  cd "$SRC"
  git apply --index --whitespace=nowarn "$PATCHES"/android17/"$1"-*.patch || die "V15 patch $1 does not apply"
  commit_own "$2"
}
apply_r14() { apply_v15 0001 "r14 V15: f_ncm packet bounds, f_fs ep0 hang"; }
apply_r15() { apply_v15 0002 "r15 V15: process_madvise, MADV_COLD, MADV_PAGEOUT, process_mrelease"; }

fn_body() { awk -v n="$2" 'index($0, n "(") && !/;$/ {f=1} f{print} /^}/{f=0}' "$1"; }  # $1 file, $2 function

r11_ok() {  # source checks of the V14 own fixes, $1 = rung
  local r="$1"
  grep -qx 'CONFIG_ARM64_ERRATUM_1286807=y' "$OUT/.config" || die "$r: erratum 1286807 off"
  grep -q 'lru_cache_add_active_or_unevictable(page, dst_vma);' \
    <<<"$(fn_body mm/userfaultfd.c mfill_atomic_install_pte | grep -A1 'mem_cgroup_commit_charge(page, memcg, false, false);')" || die "$r: uffd charge is not before the LRU add"
  if grep -q 'mem_cgroup_commit_charge' <<<"$(fn_body mm/userfaultfd.c 'static int mcopy_atomic_pte')"; then die "$r: uffd late charge still there"; fi
  if grep -q 'get_total_sleep_time_nsec' <<<"$(fn_body kernel/printk/printk.c print_time)"; then die "$r: print_time adds the sleep time"; fi
  if grep -qE 'spin_(un)?lock\(&(fe|be)->card->dpcm_lock' sound/soc/soc-pcm.c; then die "$r: dpcm_lock without irqsave"; fi
  [ "$(grep -c 'spin_lock_irqsave(&fe->card->dpcm_lock, flags);' sound/soc/soc-pcm.c)" = 7 ] || die "$r: dpcm irqsave count"
  grep -q 'console_verbose();' <<<"$(fn_body drivers/soc/qcom/watchdog_v2.c wdog_bark_handler)" || die "$r: watchdog console level"
  grep -q 'dump_cpu_task(cpu);' <<<"$(fn_body drivers/soc/qcom/watchdog_v2.c wdog_bark_handler)" || die "$r: watchdog task dump"
  grep -q -- '-(long)stat.nr_lazyfree_fail' mm/vmscan.c || die "$r: vmscan sign"
  [ "$(grep -c 'dev_desc->wspecversion = ' drivers/scsi/ufs/ufshcd.c)" = 1 ] || die "$r: ufs wspecversion count"
  grep -q 'usb_poison_urb(sc->ghl_urb);' drivers/hid/hid-sony.c || die "$r: hid-sony"
  grep -q '^SKIPPED(listed) 032-crd-9eb4c63bec' "$LOGS/picks-r1.log" || die "$r: r1/032 not skipped"
  grep -q '^SKIPPED(listed) 048-crd-ce043fc724' "$LOGS/picks-r1.log" || die "$r: r1/048 not skipped"
  check "r11: V14 own fixes" "present"
}

r12_ok() {  # $1 = rung
  local r="$1"
  grep -q 'skbn->dev = skb->dev;' drivers/net/ethernet/qualcomm/rmnet/rmnet_map_data.c || die "$r: rmnet"
  grep -q 'if (size > len || len != ALIGN(size, 4) + hdrlen)' net/qrtr/qrtr.c || die "$r: qrtr"
  grep -q 'rmb();' <<<"$(fn_body drivers/rpmsg/qcom_glink_smem.c glink_smem_rx_peak)" || die "$r: glink"
  grep -q 'buffer_accessing) < 0' <<<"$(fn_body sound/core/pcm_native.c snd_pcm_pre_start)" || die "$r: pcm start"
  grep -q 'entry_count > F2FS_ORPHANS_PER_BLOCK' fs/f2fs/checkpoint.c || die "$r: f2fs orphan"
  grep -q 'F2FS_NAME_LEN' <<<"$(fn_body fs/f2fs/inline.c f2fs_add_inline_entries)" || die "$r: f2fs inline"
  grep -q 'return w->node && !list_empty(&w->lh);' net/ipv6/ip6_fib.c || die "$r: fib6"
  if grep -q 'tasklist_lock' fs/fcntl.c; then die "$r: fcntl still takes tasklist_lock"; fi
  [ "$(grep -c 'init_rwsem(&led_cdev->trigger_lock);' drivers/leds/led-class.c)" = 1 ] || die "$r: leds"
  grep -q 'tasklet_kill(&midi->tasklet);' drivers/usb/gadget/function/f_midi.c || die "$r: f_midi"
  if grep -q '^REVERTED' "$LOGS/picks-r12.log"; then echo '  NOTE: picks reverted in r12:'; grep '^REVERTED' "$LOGS/picks-r12.log"; fi
  check "r12: picks applied / hand-ports" "$(grep -c '^APPLIED' "$LOGS/picks-r12.log") / present"
}

r13m_ok() {  # $1 = rung
  if grep -q 'mm_state.wait' mm/vmscan.c; then die "$1: MGLRU walkers still wait for each other"; fi
  check "r13m: MGLRU follow-up fixes" "present"
}

r14_ok() {  # $1 = rung
  grep -q 'block_len > to_process' <<<"$(fn_body drivers/usb/gadget/function/f_ncm.c ncm_unwrap_ntb)" || die "$1: f_ncm block length"
  grep -q 'dg_len > block_len - index' <<<"$(fn_body drivers/usb/gadget/function/f_ncm.c ncm_unwrap_ntb)" || die "$1: f_ncm datagram bounds"
  if grep -q 'exclusive_locked_irq' <<<"$(fn_body drivers/usb/gadget/function/f_fs.c ffs_ep0_read)"; then die "$1: f_fs still sleeps with the mutex"; fi
  check "r14: USB gadget fixes" "present"
}

r15_ok() {  # $1 = rung
  local s
  for s in process_madvise process_mrelease madvise_cold_or_pageout_pte_range; do
    grep -qE "^[0-9a-f]+ [tT] (sys_|SyS_|__arm64_sys_)?$s(\\.|\$)" "$OUT/System.map" || die "$1: $s not in the kernel"
  done
  grep -q '#define __NR_syscalls 449' include/uapi/asm-generic/unistd.h || die "$1: syscall table size"
  grep -q 'mm->mmap = NULL;' <<<"$(fn_body mm/mmap.c 'void exit_mmap')" || die "$1: exit_mmap leaves a stale list"
  check "r15: memory calls for Android 17" "present"
}

r10_dts_ok() {  # the only device-tree change since V12: the ramoops console zone
  local d
  case "$1" in r10|r11|r12|r13m|r14|r15*) ;; *) return 1 ;; esac
  d="$(git diff -U0 "${RUNG_BASE[r10]}"..HEAD -- arch/arm64/boot/dts | grep -E '^[-+][^-+]' || true)"
  [ "$d" = "$(printf '+\t\t\tconsole-size = <0x200000>;')" ]
}

gate() {  # $1 = rung
  local r="$1" I="$DIST/Image-$1" n
  cd "$SRC"
  echo "-- gate $r"
  check "banner" "$(grep -aoE 'Linux version [ -~]{10,120}' "$I" | head -1 || echo 'NOT FOUND')"
  # V6 assertions, all rungs
  if grep -aq 'iommu fault detected' "$I"; then die "$r: iommu panic string present"; fi
  grep -aq 'v3.4.0-legacy' "$I" || die "$r: KSU version tag missing"
  if grep -aq 'v0.0.1' "$I"; then die "$r: KSU fell back to v0.0.1"; fi
  if grep -q 'policy->object == &policy->min' drivers/cpufreq/cpufreq.c; then die "$r: V4 cpufreq guard back"; fi
  grep -q 'KSTAT_SPOOF_CTIME_TV_SEC (1 << 8)' include/linux/susfs.h || die "$r: 0007 ctime bit"
  grep -q 'kfree(new_entry);' fs/susfs.c || die "$r: 0007 kfree(new_entry)"
  grep -q 'SUSFS_VERSION "v2.4.0"' include/linux/susfs.h || die "$r: not SuSFS 2.4.0"
  grep -aq 'susfs is initialized! version: v2.4.0' "$I" || die "$r: 2.4.0 banner not in Image"
  grep -q '0x5346434e49UL' drivers/kernelsu/manager/throne_tracker.c || die "$r: throne IncFS magic"
  freezer_ok || die "$r: cgroup freezer fix missing"
  grep -q 'ksu_handle_newfstat_ret(&fd, &statbuf);' fs/stat.c || die "$r: Patch A fstat hook"
  grep -q 'KERNEL_SU_UAPI_VERSION 5' drivers/kernelsu/include/uapi/supercall.h || die "$r: KSU UAPI is not 5"
  grep -q '\.free_mark = m_free' drivers/kernelsu/manager/pkg_observer.c || die "$r: KSU free_mark (PR #1786)"
  if grep -q 'pinned_dentry' NoMount/kernel/src/nomount.c; then die "$r: NoMount #133 fix missing"; fi
  grep -q 'priv_info->dsc.pps_delay_ms = 10;' drivers/gpu/drm/msm/dsi-staging/dsi_panel.c || die "$r: 0008"
  n="$(grep -c 'dsi_mode_flags &= ~(DSI_MODE_FLAG_DFPS' drivers/gpu/drm/msm/dsi-staging/dsi_display.c)"
  [ "$n" -ge 3 ] || die "$r: 0008 DFPS guards $n < 3"
  grep -q 'POWER_SUPPLY_PROP_CHARGE_CONTROL_LIMIT' drivers/power/supply/ti/cp_qc30.c || die "$r: cp_qc30 changed shape"
  check "V6 assertions" "ok"
  if [ "$r" != r0 ]; then
    grep -q 'new_policy->min = new_policy->max;' drivers/cpufreq/cpufreq.c || die "$r: 3.1 min clamp"
    grep -q 'relation = target_freq < policy->max ? CPUFREQ_RELATION_L :' drivers/clk/qcom/clk-cpu-osm.c || die "$r: 3.1 RELATION_H"
    if grep -q 'INIT_DEFERRABLE_WORK(&hw->freq_poll_work' drivers/thermal/qcom/msm_lmh_dcvs.c; then die "$r: 3.1 LMH still deferrable"; fi
    grep -q "Couldn't get thermal level:%d" drivers/power/supply/ti/cp_qc30.c || die "$r: 3.2 cp_qc30"
    if grep -q 'hvdcp3 type %s' drivers/power/supply/ti/cp_qc30.c; then die "$r: 3.2 hvdcp3 %s"; fi
    if sed -n '/^static int qc3_get_batt_current_thermal_level/,/^}/p' drivers/power/supply/ti/cp_qc30.c \
        | grep -q 'rc'; then die "$r: 3.2 rc still used in the thermal read"; fi
    grep -q 'BLOCKING_INIT_NOTIFIER_HEAD(&edev->bnh\[index\]);' drivers/extcon/extcon.c || die "$r: extcon bnh init"
    grep -q 'cb->mapping = NULL;' drivers/media/platform/msm/vidc/venus_hfi.c || die "$r: vidc mapping reset"
    if grep -q 'pr_err("pval.intval' drivers/power/supply/ti/pd_policy_manager.c; then die "$r: PD value dumps still pr_err"; fi
    grep -aq "Couldn't get thermal level" "$I" || die "$r: 3.2 not in Image"
    if grep -aq 'val.intval: %d' "$I"; then die "$r: a per-pass val.intval dump is still in the Image"; fi
    grep -qP '^#define ds_err\tpr_err_ratelimited$' drivers/power/supply/maxim/ds28e16.c || die "$r: ds28e16 levels"
    grep -q 'return susfs_statfs_by_dentry(path->dentry, path->mnt, buf, &is_fuse);' fs/statfs.c || die "$r: SuSFS statfs"
    check "3.1-3.3 fixes (source + Image)" "present"
  fi
  if [ "$r" = r3 ] || [ "$r" = r4 ] || [ "$r" = r5 ] || [ "${r%c21}" = r6 ] || [ "${r%c21}" = r7 ] || [ "${r%c21}" = r8m ] || [ "${r%c21}" = r9 ] || [ "$r" = r9s ] || [ "${r%c21}" = r10 ] || [ "$r" = r10s ] || [ "$r" = r10d ] || [[ "$r" =~ ^r1[1-5] ]]; then
    for s in DRM_SDE_EVTLOG_DEBUG DRM_MSM_REGISTER_LOGGING MSM_SDE_ROTATOR_EVTLOG_DEBUG; do
      if grep -qx "CONFIG_$s=y" "$OUT/.config"; then die "$r: CONFIG_$s still on"; fi
    done
    check "SDE evtlog / register logging" "off"
  fi
  if [ "$r" = r4 ] || [ "$r" = r5 ] || [ "${r%c21}" = r6 ] || [ "${r%c21}" = r7 ] || [ "${r%c21}" = r8m ] || [ "${r%c21}" = r9 ] || [ "$r" = r9s ] || [ "${r%c21}" = r10 ] || [ "$r" = r10s ] || [ "$r" = r10d ] || [[ "$r" =~ ^r1[1-5] ]]; then
    if grep -q 'smblib_set_adapter_allowance' drivers/power/supply/qcom/smb5-lib.c; then die "$r: smb5 stale allowance code"; fi
    grep -q 'rc = smblib_usb_pd_adapter_allowance_override(chg, FORCE_5V);' drivers/power/supply/qcom/smb5-lib.c || die "$r: smb5 override"
    grep -q 'USBIN_ADAPTER_ALLOW_OVERRIDE_REG, FORCE_NULL);' drivers/power/supply/qcom/qpnp-smb5.c || die "$r: smb5 shutdown"
    [ "$(grep -c 'pr_info_ratelimited(x); \\' drivers/android/binder.c)" = 2 ] || die "$r: binder rate limit"
    [ "$(git -C NoMount rev-parse --short=10 HEAD)" = "$NM_SHA" ] || die "$r: NoMount moved"
    check "r4: smb5 allowance, binder rate limit" "present"
  fi
  if [ "${r%c21}" = r6 ] || [ "${r%c21}" = r7 ] || [ "${r%c21}" = r8m ] || [ "${r%c21}" = r9 ] || [ "$r" = r9s ] || [ "${r%c21}" = r10 ] || [ "$r" = r10s ] || [ "$r" = r10d ] || [[ "$r" =~ ^r1[1-5] ]]; then
    grep -q 'if (entry->type_value == type_value)' fs/susfs.c || die "$r: SuSFS 95b86d5b92"
    grep -q 'static DEFINE_HASHTABLE(SUS_AVD_ALLOWED_HLIST, 16);' fs/susfs.c || die "$r: SuSFS d85ed77b9a"
    grep -q 'pr_info_ratelimited("bad ioctl: %d\\n", ioctl_num);' drivers/char/adsprpc.c || die "$r: adsprpc"
    if grep -qx 'CONFIG_PSTORE_ZLIB_COMPRESS=y' "$OUT/.config"; then die "$r: pstore compression still on"; fi
    if grep -aq 'allocate compression buffer error' "$I"; then die "$r: pstore error string in Image"; fi
    check "r6: SuSFS fixes, pstore, adsprpc" "present"
  fi
  if [ "${r%c21}" = r7 ] || [ "${r%c21}" = r8m ] || [ "${r%c21}" = r9 ] || [ "$r" = r9s ] || [ "${r%c21}" = r10 ] || [ "$r" = r10s ] || [ "$r" = r10d ] || [[ "$r" =~ ^r1[1-5] ]]; then
    grep -q '#define BOOSTGROUPS_COUNT 8' kernel/sched/tune.c || die "$r: schedtune 8 groups"
    grep -q '!nm_backing_gone(info->r_path.dentry)) {' NoMount/kernel/src/nomount.c || die "$r: NoMount e8af5331e7"
    grep -q 'if (!capable(CAP_SYS_ADMIN)) return -ENODEV;' NoMount/kernel/src/nomount.c || die "$r: NoMount 79ed62193d"
    grep -q 'scnprintf(boost_buf, sizeof(boost_buf), "%s", buf);' drivers/thermal/thermal_core.c || die "$r: thermal boost store"
    grep -q 'return snprintf(buf, PAGE_SIZE, "%s", boost_buf);' drivers/thermal/thermal_core.c || die "$r: thermal boost show"
    grep -q 'sg_policy->cached_raw_freq = 0;' kernel/sched/cpufreq_schedutil.c || die "$r: schedutil cache reset"
    check "r7: schedtune 8, NoMount x2, thermal boost" "present"
  fi
  if [ "${r%c21}" = r9 ] || [ "$r" = r9s ] || [ "${r%c21}" = r10 ] || [ "$r" = r10s ] || [ "$r" = r10d ] || [[ "$r" =~ ^r1[1-5] ]]; then
    r9_config_ok
    grep -q 'marked: %u, unmarked: %u' drivers/kernelsu/hook/hook_manager.c || die "$r: KSU PR #1718"
    grep -q 'wcd_spi->clk_users--;' techpack/audio/asoc/codecs/wcd-spi.c || die "$r: wcd-spi vote fix"
    [ "$(grep -c 'wcd_spi->clk_users--;' techpack/audio/asoc/codecs/wcd-spi.c)" = 2 ] || die "$r: wcd-spi vote fix count"
    if grep -q 'define pr_info pr_err' drivers/power/supply/ti/cp_qc30.c; then die "$r: cp_qc30 pr_info still pr_err"; fi
    grep -q 'compressed_bw_ab = CAM_CPAS_DEFAULT_AXI_BW;' drivers/media/platform/msm/camera/cam_icp/icp_hw/bps_hw/bps_core.c || die "$r: BPS ab vote"
    grep -q 'page_cluster = 0;' mm/swap.c || die "$r: page-cluster 0"
    grep -q 'obj-y += stub/ audio/ data/' techpack/Kbuild || die "$r: techpack/data"
    [ -f "$OUT/techpack/data/drivers/rmnet/perf/rmnet_perf.o" ] || die "$r: rmnet_perf not built"
    [ -f "$OUT/techpack/data/drivers/rmnet/shs/rmnet_shs.o" ] || die "$r: rmnet_shs not built"
    if grep -qE '^#define (w_)?tmp_match_length[[:space:]]+[xw]18' lib/lz4/lz4armv8/lz4armv8.S; then die "$r: lz4armv8 still uses x18"; fi
    grep -qE '^#define tmp_match_length[[:space:]]+x6$' lib/lz4/lz4armv8/lz4armv8.S || die "$r: lz4armv8 x6 define missing"
    if grep -aq 0xmehr4b "$I"; then die "$r: a personal name is inside the kernel Image"; fi
    # the kernel version string stays the official one
    grep -aq 'Linux version 4.14.357-openela-perf (builder@AnymoreProject)' "$I" || die "$r: kernel version is not the official string"
    if grep -aoE 'Linux version [ -~]{10,200}' "$I" | grep -q 0xmehr4b; then die "$r: name in kernel version"; fi
    check "r9: V12 fixes, configs, signature" "present"
  fi
  if [ "${r%c21}" = r10 ] || [ "$r" = r10s ] || [ "$r" = r10d ] || [[ "$r" =~ ^r1[1-5] ]]; then
    r10_config_ok
    grep -q 'if (!kgsl_process_private_get(p))' drivers/gpu/msm/kgsl_iommu.c || die "$r: KGSL ref under the lock"
    grep -A2 'pagefault_suppression_count++;' drivers/gpu/msm/kgsl_iommu.c | grep -q 'kgsl_process_private_put(private);' || die "$r: KGSL suppressed-fault put"
    [ "$(grep -c 'spin_lock(&chg->typec_pr_lock);' drivers/power/supply/qcom/smb5-lib.c)" = 3 ] || die "$r: smb5 power-role lock count"
    [ "$(grep -c 'spin_unlock(&chg->typec_pr_lock);' drivers/power/supply/qcom/smb5-lib.c)" = 3 ] || die "$r: smb5 power-role unlock count"
    grep -q 'static DECLARE_DEFERRABLE_WORK(kfence_timer, toggle_allocation_gate);' mm/kfence/core.c || die "$r: KFENCE deferrable timer"
    if grep -qw 'g_watch' fs/susfs.c || grep -q 'static struct fsnotify_group \*g;' fs/susfs.c; then die "$r: SuSFS statics not renamed"; fi
    for x in sm8150-v2-xiaomi.dtb sm8150p-xiaomi.dtb sm8150p-v2-xiaomi.dtb sm8150-xiaomi.dtb; do
      dtc -q -I dtb -O dts "$OUT/arch/arm64/boot/dts/qcom/$x" 2>/dev/null | grep -A8 'ramoops@a1600000' \
        | grep -q 'console-size = <0x200000>;' || die "$r: $x has no ramoops console zone"
    done
    if grep -aq "$WORK/" "$I"; then die "$r: the build path is inside the kernel Image"; fi
    grep -q '^static int download_mode = 0;' drivers/power/reset/msm-poweroff.c || die "$r: download mode still on by default"
    check "r10: V13 fixes, configs, crash log" "present"
  fi
  if [[ "$r" =~ ^r1[1-5] ]]; then r11_ok "$r"; fi
  if [[ "$r" =~ ^r1[2-5] ]]; then r12_ok "$r"; fi
  if [[ "$r" =~ ^r1[345] ]]; then r13m_ok "$r"; fi
  if [[ "$r" =~ ^r1[45] ]]; then r14_ok "$r"; fi
  if [[ "$r" =~ ^r15 ]]; then r15_ok "$r"; fi
  n="$(sha256sum "$DIST/dtbo-$r.img" | cut -d' ' -f1)"
  [ "$n" = "$V6_DTBO_SHA" ] || die "$r: dtbo.img differs from V3-V6 ($n)"
  check "dtbo.img" "identical to V3-V6"
  n="$(sha256sum "$DIST/dtb-$r.img" | cut -d' ' -f1)"
  if [ "$n" = "$V6_DTB_SHA" ]; then
    check "dtb.img" "identical to V6"
  else
    git diff --stat v6-state..HEAD -- arch/arm64/boot/dts | tail -5 > "$LOGS/dtb-diff-$r.txt"
    [ -s "$LOGS/dtb-diff-$r.txt" ] || die "$r: dtb.img changed with no dts change in git"
    [ "$r" = r2 ] || r10_dts_ok "$r" || git diff --quiet "${RUNG_BASE[$r]}"..HEAD -- arch/arm64/boot/dts \
      || die "$r: a non-brickport rung changed the device tree"
    check "dtb.img" "CHANGED by dts commits, see logs/dtb-diff-$r.txt"
  fi
  check "new compiler warnings vs r0" "$(grep -c . "$LOGS/new-warnings-$r.txt" || true)"
}

package() {  # $1 = rung, $2 = label
  local r="$1" z
  cd "$AK3"
  git checkout -qf "$AK3_SHA"
  git clean -qfdx
  # V3-V6 layout: no template ramdisk/patch payloads, an empty modules tree.
  rm -rf ramdisk patch modules
  mkdir -p modules/system/lib/modules
  touch modules/system/lib/modules/placeholder
  # The variable names must match this AK3 pin's tools/ak3-core.sh (renamed to upper
  # case in AK3 ad53675d2e, 2024). V7 used the old names and could not find the partition.
  grep -q 'case \$BLOCK in' tools/ak3-core.sh && grep -q 'RAMDISK=\$AKHOME/ramdisk;' tools/ak3-core.sh \
    || die "AK3 $AK3_SHA: ak3-core.sh variable names changed; update anykernel.sh"
  sed "s/@KSTRING@/$2/" > anykernel.sh <<'AK'
### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
properties() { '
kernel.string=@KSTRING@
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=vayu
device.name2=bhima
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

# boot shell variables (vayu/bhima: non-A/B, header v2 boot, separate dtbo)
BLOCK=boot;
IS_SLOT_DEVICE=0;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# V12+: staged output; progress goes to the recovery bar
ak_bar() { [ -n "$OUTFD" ] && echo "set_progress $1" >> /proc/self/fd/$OUTFD 2>/dev/null; sleep 0.25 2>/dev/null || sleep 1; }
ak_line() { ui_print "$1"; ak_bar "$2"; }
ak_line " " 0.10;
ak_line "  [=>        ]  NEXT V15 for vayu/bhima" 0.20;
ak_line "  [===>      ]  AnymoreProject | Rebuilds by 0xmehr4b" 0.30;
ak_line "  [=====>    ]  unpacking the current boot image" 0.40;

# boot install
# The ramdisk is not modified: dump_boot unpacks it, write_boot repacks it
# unchanged, writes Image + dtb.img into the boot image, then flashes dtbo.img.
dump_boot;

ak_line "  [=======>  ]  writing Image + dtb, flashing dtbo" 0.70;
write_boot;
ak_line "  [==========]  done" 1.00;
ui_print " ";
ui_print "  *  NEXT V15  -  AnymoreProject | Rebuilds by 0xmehr4b  *";
ui_print "  *  KernelSU-Next | SuSFS 2.4.0 | NoMount  *";
ui_print "  keep your boot + dtbo backup; reboot now";
ui_print " ";
## end boot install
AK
  # A lower-case name here is unset in AK3 and expands to "": $ramdisk/* would be /*.
  if grep -qE '^(block|is_slot_device|ramdisk_compression|patch_vbmeta_flag)=|\$ramdisk' anykernel.sh; then
    die "$r: anykernel.sh uses pre-2024 AK3 variable names"
  fi
  cat > banner <<'BN'
 _   _ _______  _______  __     ___ ____
| \ | | ____\ \/ /_   _| \ \   / / | ___|
|  \| |  _|  \  /  | |    \ \ / /| |___ \
| |\  | |___ /  \  | |     \ V / | |___) |
|_| \_|_____/_/\_\ |_|      \_/  |_|____/

   POCO X3 Pro  vayu/bhima  Linux 4.14
   KernelSU-Next | SuSFS 2.4.0 | NoMount
   MGLRU | uffd GC | KFENCE | crash log

   AnymoreProject  |  Rebuilds by 0xmehr4b
BN
  cp "$DIST/Image-$r" Image
  cp "$DIST/dtb-$r.img" dtb.img
  cp "$DIST/dtbo-$r.img" dtbo.img
  z="$DIST/vayu-NEXT-V15-$r-$STAMP.zip"
  zip -r9 "$z" . -x '.git/*' '.github/*' 'README.md' '*.zip' >/dev/null
  echo "  zip: $z"
  bash "$HERE/test/ak3-test.sh" "$z" "$STOCK_BOOT" "$DIST/Image-$r" "$DIST/dtb-$r.img" \
    "$DIST/dtbo-$r.img" > "$LOGS/ak3-test-$r.log" 2>&1 \
    || { tail -40 "$LOGS/ak3-test-$r.log"; die "$r: zip install test failed"; }
  check "zip install test (fake vayu partitions)" "$(tail -1 "$LOGS/ak3-test-$r.log")"
}

declare -A RUNG_BASE

step "8. AnyKernel3 @ $AK3_SHA"
if [ ! -d "$AK3/.git" ]; then git clone -q "$AK3_REPO" "$AK3"; fi
cd "$AK3"; git fetch -q origin

if [ "${CORE:-0}" = 1 ]; then
  step "CORE: complete V15 source, one compile ($TOOLCHAIN)"
  for r in r1 r2 r3 r5 r7 r9 r10 r12; do : > "$LOGS/picks-$r.log"; done
  cd "$SRC"
  apply_picks r1
  python3 -I "$HERE/edits.py" r1v9 || die "r1 own edits failed"
  commit_own "r1 fixes"
  apply_brickports
  apply_picks r2
  apply_picks r3
  scripts/config --file arch/arm64/configs/vayu_defconfig \
    -d DRM_SDE_EVTLOG_DEBUG -d DRM_MSM_REGISTER_LOGGING -d MSM_SDE_ROTATOR_EVTLOG_DEBUG
  commit_own "r3 SDE evtlog and register logging off"
  python3 -I "$HERE/edits.py" r4 || die "r4 own edits failed"
  commit_own "r4"
  apply_picks r5
  apply_r6
  apply_r7
  apply_mglru
  apply_r9
  apply_r10
  apply_r11
  apply_r12
  apply_r13m
  apply_r14
  apply_r15
  echo "core source tree: $(git rev-parse HEAD^{tree})"
  grep -c '^APPLIED' "$LOGS/picks-r10.log" | sed 's/^/  r10 picks applied: /'
  grep -v '^APPLIED' "$LOGS/picks-r10.log" || true
  rm -rf "$OUT"
  defconfig
  run_make core || { grep -nE 'error:|undefined (symbol|reference)' "$LOGS/make-core.log" | head -40; die "core compile failed"; }
  warnings_of "$LOGS/make-core.log" > "$LOGS/warnings-core.txt"
  echo "core warnings: $(grep -c . "$LOGS/warnings-core.txt" || true)"
  grep -aoE 'Linux version [ -~]{10,160}' "$OUT/arch/arm64/boot/Image" | head -1
  grep -aoE 'susfs is initialized! version: v[0-9.]+' "$OUT/arch/arm64/boot/Image" | head -1
  if grep -aq 'allocate compression buffer error' "$OUT/arch/arm64/boot/Image"; then echo "WARN pstore string present"; fi
  r9_config_ok
  r10_config_ok
  r11_ok core; r12_ok core; r13m_ok core; r14_ok core; r15_ok core
  echo "core: build-path strings in Image: $(grep -aoc "$WORK/" "$OUT/arch/arm64/boot/Image" || true)"
  [ -f "$OUT/techpack/data/drivers/rmnet/perf/rmnet_perf.o" ] || die "core: rmnet_perf not built"
  if grep -aq 0xmehr4b "$OUT/arch/arm64/boot/Image"; then die "core: a personal name is inside the kernel Image"; fi
  grep -aq 'Linux version 4.14.357-openela-perf (builder@AnymoreProject)' "$OUT/arch/arm64/boot/Image" || die "core: kernel version is not official"
  cp "$OUT/.config" "$DIST/config-core"
  echo "CORE OK"
  exit 0
fi

# ---------------------------------------------------------------- r0
step "r0. V6 source state: warning baseline"
cd "$SRC"
rm -rf "$OUT"
defconfig
run_make r0 || { grep -nE 'error:' "$LOGS/make-r0.log" | head; die "r0 (V6 state) does not build"; }
warnings_of "$LOGS/make-r0.log" > "$LOGS/warnings-r0.txt"
: > "$LOGS/new-warnings-r0.txt"
images r0
gate r0
echo "  r0 baseline warnings: $(grep -c . "$LOGS/warnings-r0.txt" || true)"

# ---------------------------------------------------------------- r1
step "r1. fixes"
cd "$SRC"
RUNG_BASE[r1]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r1.log"
apply_picks r1
python3 -I "$HERE/edits.py" r1v9 || die "r1 own edits failed"
commit_own "r1 fixes: 3.1 tolerant, cp_qc30, ds28e16 (statfs f_flags already in 2.4.0 base)"
build_rung r1 "${RUNG_BASE[r1]}"
images r1; gate r1
package r1 "NEXT V15-r1 | AnymoreProject | Rebuilds by 0xmehr4b"

# ---------------------------------------------------------------- r2
step "r2. brickports + storage/mm/sched fixes"
cd "$SRC"
RUNG_BASE[r2]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r2.log"
apply_brickports
apply_picks r2
defconfig
build_rung r2 "${RUNG_BASE[r2]}"
images r2; gate r2
package r2 "NEXT V15-r2 | AnymoreProject | Rebuilds by 0xmehr4b"

# ---------------------------------------------------------------- r3
step "r3. display/GPU commit path = V7 code"
cd "$SRC"
RUNG_BASE[r3]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r3.log"
apply_picks r3
scripts/config --file arch/arm64/configs/vayu_defconfig \
  -d DRM_SDE_EVTLOG_DEBUG -d DRM_MSM_REGISTER_LOGGING -d MSM_SDE_ROTATOR_EVTLOG_DEBUG
commit_own "r3 SDE evtlog and register logging off"
defconfig
build_rung r3 "${RUNG_BASE[r3]}"
images r3; gate r3
package r3 "NEXT V15-r3 | AnymoreProject | Rebuilds by 0xmehr4b"

# ---------------------------------------------------------------- r4
step "r4. V8: smb5 adapter allowance, binder log rate limit"
cd "$SRC"
RUNG_BASE[r4]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r4.log"
python3 -I "$HERE/edits.py" r4 || die "r4 own edits failed"
commit_own "r4 V8: smb5 adapter allowance override, binder log rate limit"
build_rung r4 "${RUNG_BASE[r4]}"
images r4; gate r4
package r4 "NEXT V15-r4 | AnymoreProject | Rebuilds by 0xmehr4b"

# ---------------------------------------------------------------- r5
step "r5. procfs/smaps/IDA mainline backports (Anymore 17-ksu) = V8"
cd "$SRC"
RUNG_BASE[r5]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r5.log"
apply_picks r5
build_rung r5 "${RUNG_BASE[r5]}"
images r5; gate r5
package r5 "NEXT V15-r5 | AnymoreProject | Rebuilds by 0xmehr4b"

# ---------------------------------------------------------------- r6
step "r6. V10: SuSFS upstream fixes, pstore, adsprpc log rate limit"
cd "$SRC"
RUNG_BASE[r6]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r6.log"
apply_r6
defconfig
build_rung r6 "${RUNG_BASE[r6]}"
images r6; gate r6
package r6 "NEXT V15-r6 (= V10 content) | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r6"

# ---------------------------------------------------------------- r7
step "r7. V11: schedtune 8 groups, crDroid 12-15 picks, NoMount one-liners, thermal boost fix"
cd "$SRC"
RUNG_BASE[r7]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r7.log"
apply_r7
defconfig
build_rung r7 "${RUNG_BASE[r7]}"
images r7; gate r7
package r7 "NEXT V15-r7 (= V11 no-MGLRU) | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r7"
MAIN=r7

[ "${MGLRU:-1}" = 1 ] || die "V15 needs MGLRU=1"
if true; then
  step "r8m. V11 main: r7 + multi-gen LRU (Anymore mglru, 32 commits, all or nothing)"
  cd "$SRC"
  RUNG_BASE[r8m]="$(git rev-parse HEAD)"
  apply_mglru
  rm -rf "$OUT"
  defconfig
  grep -qx 'CONFIG_LRU_GEN_ENABLED=y' "$OUT/.config" || die "r8m: LRU_GEN_ENABLED not in .config"
  run_make r8m || { grep -nE 'error:|undefined symbol' "$LOGS/make-r8m.log" | head -20; die "r8m: MGLRU does not build"; }
  warnings_of "$LOGS/make-r8m.log" > "$LOGS/warnings-r8m.txt"
  comm -13 "$LOGS/warnings-r0.txt" "$LOGS/warnings-r8m.txt" > "$LOGS/new-warnings-r8m.txt"
  if [ -s "$LOGS/new-warnings-r8m.txt" ]; then cat "$LOGS/new-warnings-r8m.txt"; die "r8m: new compiler warnings"; fi
  images r8m; gate r8m
  grep -aq 'lru_gen' "$DIST/Image-r8m" || die "r8m: no lru_gen in Image"
  check "r8m: multi-gen LRU" "built in, enabled by default"
  package r8m "NEXT V15-r8m (= V11 main) | AnymoreProject | Rebuilds by 0xmehr4b"
  cp "$OUT/.config" "$DIST/config-r8m"
  MAIN=r8m
fi

# ---------------------------------------------------------------- r9
step "r9. V12 main: phone-found fixes, crDroid picks, uffd/LSE/KFENCE/stack-zero/HZ 300, signature"
cd "$SRC"
RUNG_BASE[r9]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r9.log"
apply_r9
rm -rf "$OUT"
defconfig
r9_config_ok
build_rung r9 "${RUNG_BASE[r9]}"
images r9; gate r9
package r9 "NEXT V15-r9 (= V12 main) | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r9"
MAIN=r9

# ---------------------------------------------------------------- r10
step "r10. V13 main: crash log, KFENCE deferrable, HZ 100, crDroid 12-15..12-20, KGSL + smb5 hand-ports"
cd "$SRC"
RUNG_BASE[r10]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r10.log"
apply_r10
rm -rf "$OUT"
defconfig
r9_config_ok
r10_config_ok
build_rung r10 "${RUNG_BASE[r10]}"
images r10; gate r10
package r10 "NEXT V15-r10 (= V13 minus 2 picks) | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r10"
MAIN=r10

# ---------------------------------------------------------------- r11
step "r11. V14 own fixes"
cd "$SRC"
RUNG_BASE[r11]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r11.log"
apply_r11
rm -rf "$OUT"
defconfig
r9_config_ok
r10_config_ok
build_rung r11 "${RUNG_BASE[r11]}"
images r11; gate r11
package r11 "NEXT V15-r11 | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r11"
MAIN=r11

# ---------------------------------------------------------------- r12
step "r12. CIP security/stability fixes + hand-ports = V14 fallback"
cd "$SRC"
RUNG_BASE[r12]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r12.log"
apply_r12
rm -rf "$OUT"
defconfig
r9_config_ok
r10_config_ok
build_rung r12 "${RUNG_BASE[r12]}"
images r12; gate r12
package r12 "NEXT V15-r12 (= V14 fallback) | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r12"
MAIN=r12

# ---------------------------------------------------------------- r13m
step "r13m. V14 main: MGLRU follow-up fixes"
cd "$SRC"
RUNG_BASE[r13m]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r13m.log"
apply_r13m
rm -rf "$OUT"
defconfig
r9_config_ok
r10_config_ok
build_rung r13m "${RUNG_BASE[r13m]}"
images r13m; gate r13m
grep -aq 'lru_gen' "$DIST/Image-r13m" || die "r13m: no lru_gen in Image"
package r13m "NEXT V15-r13m (= V14 main) | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r13m"
MAIN=r13m

# ---------------------------------------------------------------- r14
step "r14. V15 fallback: USB gadget fixes"
cd "$SRC"
RUNG_BASE[r14]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r14.log"
apply_r14
rm -rf "$OUT"
defconfig
r9_config_ok
r10_config_ok
build_rung r14 "${RUNG_BASE[r14]}"
images r14; gate r14
grep -aq 'lru_gen' "$DIST/Image-r14" || die "r14: no lru_gen in Image"
package r14 "NEXT V15 fallback | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r14"
MAIN=r14

# ---------------------------------------------------------------- r15
step "r15. V15 main: memory calls for Android 17"
cd "$SRC"
RUNG_BASE[r15]="$(git rev-parse HEAD)"
: > "$LOGS/picks-r15.log"
apply_r15
rm -rf "$OUT"
defconfig
r9_config_ok
r10_config_ok
build_rung r15 "${RUNG_BASE[r15]}"
images r15; gate r15
grep -aq 'lru_gen' "$DIST/Image-r15" || die "r15: no lru_gen in Image"
package r15 "NEXT V15 | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r15"
MAIN=r15

# ---------------------------------------------------------------- r15s
step "r15s. r15 + Shadow Call Stack (separate zip)"
cd "$SRC"
RUNG_BASE[r15s]="$(git rev-parse HEAD)"
scripts/config --file arch/arm64/configs/vayu_defconfig -e SHADOW_CALL_STACK
commit_own "r15s V15: shadow call stack"
SCS_COMMIT="$(git rev-parse HEAD)"
grep -rnwE 'x18|w18' --include=*.S arch/arm64 lib drivers techpack 2>/dev/null > "$LOGS/x18-users.txt" || true
echo "  x18 users in assembly (review): $(grep -c . "$LOGS/x18-users.txt" || true)"
rm -rf "$OUT"
defconfig
grep -qx 'CONFIG_SHADOW_CALL_STACK=y' "$OUT/.config" || die "r15s: SHADOW_CALL_STACK not in .config"
run_make r15s || { grep -nE 'error:|undefined symbol' "$LOGS/make-r15s.log" | head -20; die "r15s: SCS does not build"; }
warnings_of "$LOGS/make-r15s.log" > "$LOGS/warnings-r15s.txt"
comm -13 "$LOGS/warnings-r0.txt" "$LOGS/warnings-r15s.txt" > "$LOGS/new-warnings-r15s.txt"
if [ -s "$LOGS/new-warnings-r15s.txt" ]; then cat "$LOGS/new-warnings-r15s.txt"; die "r15s: new compiler warnings"; fi
images r15s; gate r15s
package r15s "NEXT V15 SCS | AnymoreProject | Rebuilds by 0xmehr4b"
cp "$OUT/.config" "$DIST/config-r15s"
cd "$SRC"   # package() leaves us in $AK3
"${G[@]}" revert --no-edit "$SCS_COMMIT" >/dev/null || die "r15s: revert of the SCS commit failed"
grep -q '^# CONFIG_SHADOW_CALL_STACK is not set' arch/arm64/configs/vayu_defconfig || die "r15s: SCS still on after revert"

if [ "$TOOLCHAIN" != aosp21 ]; then
  C21="${MAIN}c21"
  step "$C21. same $MAIN source, AOSP clang 21 (compiler A/B copy)"
  RUNG_BASE[$C21]="${RUNG_BASE[$MAIN]}"
  fetch_toolchain aosp21
  export PATH="$CLANG21/bin:$PATH"
  clang --version | head -1
  rm -rf "$OUT"
  defconfig
  run_make "$C21" || die "$C21 does not build with clang 21"
  warnings_of "$LOGS/make-$C21.log" > "$LOGS/warnings-$C21.txt"
  : > "$LOGS/new-warnings-$C21.txt"
  images "$C21"; gate "$C21"
  grep -aq 'lru_gen' "$DIST/Image-$C21" || die "$C21: no lru_gen in Image"
  package "$C21" "NEXT V15 (clang 21 copy) | AnymoreProject | Rebuilds by 0xmehr4b"
  export PATH="$CLANG/bin:$PATH"
fi

# ---------------------------------------------------------------- summary
step "summary"
cd "$SRC"
for r in r1 r2 r3 r4 r5 r6 r7 r9 r10 r12; do
  printf '  %s: applied %s, present %s, skipped %s, reverted %s\n' "$r" \
    "$(grep -c '^APPLIED' "$LOGS/picks-$r.log" || true)" \
    "$(grep -c '^PRESENT' "$LOGS/picks-$r.log" || true)" \
    "$(grep -c '^SKIPPED' "$LOGS/picks-$r.log" || true)" \
    "$(grep -c '^REVERTED' "$LOGS/picks-$r.log" || true)"
done
git log --format='%h %s' v6-state..HEAD > "$LOGS/v15-commits.txt"
git diff --stat v6-state..HEAD | tail -1
echo "KernelSU-Next commits: $KSU_COUNT"
(cd "$DIST" && sha256sum vayu-NEXT-V15-*.zip Image-r* dtb-r*.img dtbo-r*.img > SHA256SUMS)
cat "$DIST/SHA256SUMS"
printf '\nDONE. Output: %s\n' "$DIST"
